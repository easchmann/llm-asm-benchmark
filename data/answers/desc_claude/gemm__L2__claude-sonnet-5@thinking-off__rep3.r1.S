# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C = alpha * A*B + beta*C
#
# Args (SysV):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B
#
# Row-major: C[i*nj+j], A[i*nk+k], B[k*nj+j]

    .text
    .globl gemm
    .type gemm, @function

gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save scalar args that we need across the whole function
    # ni -> r10, nj -> r11, nk -> r12, C -> r13, A -> r14, B -> r15
    movq    %rdi, %r10        # ni
    movq    %rsi, %r11        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # C
    movq    %r8,  %r14        # A
    movq    %r9,  %r15        # B

    # broadcast alpha, beta
    vbroadcastsd %xmm0, %ymm8   # alpha broadcast (ymm8)
    vbroadcastsd %xmm1, %ymm9   # beta broadcast  (ymm9)
    vmovapd %xmm0, %xmm10       # alpha scalar (xmm10)
    vmovapd %xmm1, %xmm11       # beta scalar  (xmm11)

    testq   %r10, %r10
    jle     .Ldone
    testq   %r11, %r11
    jle     .Ldone
    testq   %r12, %r12
    jle     .Lscale_only_check

    # row counter i in rbx
    xorq    %rbx, %rbx

.Lrow_loop:
    # Compute row pointers:
    # Crow = C + i*nj*8   -> rbp
    # Arow = A + i*nk*8   -> r12... can't, r12 holds nk. Use r8 but save/restore per row is fine
    # since r8/r9 are scratch within a row and we recompute them each row.
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %rbp   # rbp = Crow pointer

    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %r8    # r8 = Arow pointer (A + i*nk), scratch for this row

    # j loop: process columns in chunks of 4 (AVX), remainder scalar
    xorq    %rcx, %rcx            # rcx = j

    movq    %r11, %rax
    andq    $-4, %rax             # rax = nj rounded down to multiple of 4
    cmpq    $0, %rax
    je      .Ljrem_setup

.Ljcol_loop:
    # accumulator = 0
    vxorpd  %ymm2, %ymm2, %ymm2

    xorq    %rdx, %rdx            # k = 0
.Lk_loop:
    cmpq    %r12, %rdx
    jge     .Lk_done

    # a = A[i*nk + k]  -> scalar broadcast
    vbroadcastsd (%r8,%rdx,8), %ymm3

    # Brow pointer = B + k*nj*8 ; load B[k, j..j+3]
    movq    %rdx, %rax
    imulq   %r11, %rax
    leaq    (%r15,%rax,8), %r9
    vmovupd (%r9,%rcx,8), %ymm4

    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    incq    %rdx
    jmp     .Lk_loop

.Lk_done:
    # multiply accum by alpha
    vmulpd  %ymm8, %ymm2, %ymm2

    # load C[i, j..j+3], multiply by beta, add
    vmovupd (%rbp,%rcx,8), %ymm6
    vmulpd  %ymm9, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd %ymm2, (%rbp,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Ljcol_loop

.Ljrem_setup:
    # remainder columns, scalar
    cmpq    %r11, %rcx
    jge     .Lrow_next

.Ljrem_loop:
    vxorpd  %xmm2, %xmm2, %xmm2    # scalar accumulator

    xorq    %rdx, %rdx
.Lkrem_loop:
    cmpq    %r12, %rdx
    jge     .Lkrem_done

    vmovsd  (%r8,%rdx,8), %xmm3    # A[i,k]

    movq    %rdx, %rax
    imulq   %r11, %rax
    leaq    (%r15,%rax,8), %r9
    vmovsd  (%r9,%rcx,8), %xmm4    # B[k,j]

    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    incq    %rdx
    jmp     .Lkrem_loop

.Lkrem_done:
    vmulsd  %xmm10, %xmm2, %xmm2   # *alpha

    vmovsd  (%rbp,%rcx,8), %xmm6
    vmulsd  %xmm11, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    vmovsd  %xmm2, (%rbp,%rcx,8)

    incq    %rcx
    cmpq    %r11, %rcx
    jl      .Ljrem_loop

.Lrow_next:
    incq    %rbx
    cmpq    %r10, %rbx
    jl      .Lrow_loop

    jmp     .Ldone

.Lscale_only_check:
    # nk == 0: result is just beta*C (A*B contributes nothing, nk=0)
    xorq    %rbx, %rbx
.Lscale_row_loop:
    cmpq    %r10, %rbx
    jge     .Ldone

    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %rbp

    xorq    %rcx, %rcx
    movq    %r11, %rax
    andq    $-4, %rax
    cmpq    $0, %rax
    je      .Lscale_jrem_setup

.Lscale_jcol_loop:
    vmovupd (%rbp,%rcx,8), %ymm6
    vmulpd  %ymm9, %ymm6, %ymm6
    vmovupd %ymm6, (%rbp,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lscale_jcol_loop

.Lscale_jrem_setup:
    cmpq    %r11, %rcx
    jge     .Lscale_row_next

.Lscale_jrem_loop:
    vmovsd  (%rbp,%rcx,8), %xmm6
    vmulsd  %xmm11, %xmm6, %xmm6
    vmovsd  %xmm6, (%rbp,%rcx,8)
    incq    %rcx
    cmpq    %r11, %rcx
    jl      .Lscale_jrem_loop

.Lscale_row_next:
    incq    %rbx
    jmp     .Lscale_row_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemm, .-gemm
