# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Arguments (SysV AMD64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

.globl gesummv
.type gesummv,@function

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    # Save alpha, beta into xmm registers we keep: xmm14 = alpha, xmm15 = beta
    movsd   %xmm0, %xmm14
    movsd   %xmm1, %xmm15

    # Save pointers in callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %rbp      # n
    movq    %rsi, %r12      # A
    movq    %rdx, %r13      # B
    movq    %rcx, %r14      # tmp (unused for storing but kept per spec)
    movq    %r8,  %r15      # x
    movq    %r9,  %rbx      # y

    xorq    %r10, %r10      # i = 0

.Lrow_loop:
    cmpq    %rbp, %r10
    jge     .Lend_rows

    # row pointers: A + i*n*8, B + i*n*8
    movq    %r10, %rax
    imulq   %rbp, %rax
    leaq    (%r12,%rax,8), %r8    # row A ptr
    leaq    (%r13,%rax,8), %r9    # row B ptr

    xorpd   %xmm2, %xmm2    # sum_A
    xorpd   %xmm3, %xmm3    # sum_B

    xorq    %rcx, %rcx      # j = 0
    movq    %rbp, %r11
    # vectorized loop, 4 doubles at a time using AVX
    movq    %r11, %rdx
    andq    $-4, %rdx        # rdx = n rounded down to multiple of 4

    vxorpd  %ymm4, %ymm4, %ymm4   # accA
    vxorpd  %ymm5, %ymm5, %ymm5   # accB

    testq   %rdx, %rdx
    jz      .Lscalar_tail

.Lvec_loop:
    cmpq    %rdx, %rcx
    jge     .Lscalar_tail

    vmovupd (%r8,%rcx,8), %ymm6      # A row chunk
    vmovupd (%r9,%rcx,8), %ymm7      # B row chunk
    vmovupd (%r15,%rcx,8), %ymm8     # x chunk

    vmulpd  %ymm8, %ymm6, %ymm6
    vmulpd  %ymm8, %ymm7, %ymm7

    vaddpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm5, %ymm5

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lscalar_tail:
    # horizontal sum of ymm4 -> xmm2 (sum_A), ymm5 -> xmm3 (sum_B)
    vextractf128 $1, %ymm4, %xmm9
    vaddpd  %xmm9, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovsd  %xmm4, %xmm2

    vextractf128 $1, %ymm5, %xmm9
    vaddpd  %xmm9, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovsd  %xmm5, %xmm3

.Lscalar_loop:
    cmpq    %r11, %rcx
    jge     .Lrow_done

    movsd   (%r8,%rcx,8), %xmm6
    movsd   (%r15,%rcx,8), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm2

    movsd   (%r9,%rcx,8), %xmm8
    mulsd   %xmm7, %xmm8
    addsd   %xmm8, %xmm3

    incq    %rcx
    jmp     .Lscalar_loop

.Lrow_done:
    # tmp[i] = sum_A
    movsd   %xmm2, (%r14,%r10,8)

    # y[i] = alpha*sum_A + beta*sum_B
    movsd   %xmm14, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm15, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, (%rbx,%r10,8)

    incq    %r10
    jmp     .Lrow_loop

.Lend_rows:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

.size gesummv, .-gesummv
