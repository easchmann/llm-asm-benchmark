    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # constants
    movsd   .Ldouble_0p2(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm14        # 0.2 replicated

    # n-1
    movq    %r13, %rbx
    decq    %rbx                # rbx = n-1 (last valid index, inclusive)
    # row size in bytes
    leaq    (,%r13,8), %r10     # r10 = n*8

    # total iterations
    movq    %r12, %r9
    testq   %r9, %r9
    jz      .Lend

.Ltloop:
    # ---- B = stencil(A) ----
    movq    $1, %r8             # i = 1
.LB_row_loop:
    cmpq    %rbx, %r8
    jge     .LB_done

    # compute row offsets
    movq    %r8, %rax
    imulq   %r13, %rax          # i*n
    leaq    (%r14,%rax,8), %rsi # A[i]
    leaq    (%r15,%rax,8), %rdi # B[i]

    # north row A[i-1]
    movq    %r8, %rcx
    decq    %rcx
    imulq   %r13, %rcx
    leaq    (%r14,%rcx,8), %r11

    # south row A[i+1]
    leaq    (%rsi,%r10), %rdx   # A[i+1]

    # j loop
    movq    $1, %rcx            # j = 1
    # vectorized part: while (j + 3 < n-1)  i.e. j+3 <= n-2, so j <= n-4
    movq    %rbx, %rax
    subq    $3, %rax            # rax = n-4 (last j for vector)
    cmpq    %rax, %rcx
    jg      .LB_scalar_start

.LB_vec_loop:
    vmovupd (%rsi,%rcx,8), %ymm0
    vmovupd -8(%rsi,%rcx,8), %ymm1
    vmovupd  8(%rsi,%rcx,8), %ymm2
    vmovupd (%r11,%rcx,8), %ymm3
    vmovupd (%rdx,%rcx,8), %ymm4

    vaddpd  %ymm0, %ymm1, %ymm5
    vaddpd  %ymm2, %ymm3, %ymm6
    vaddpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  %ymm14, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jle     .LB_vec_loop

.LB_scalar_start:
    # scalar part for remaining j
.LB_scalar_loop:
    cmpq    %rbx, %rcx
    jge     .LB_next_i

    # scalar computation for one element
    movq    %rcx, %rax
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  -8(%rsi,%rax,8), %xmm1
    vmovsd  8(%rsi,%rax,8), %xmm2
    vmovsd  (%r11,%rax,8), %xmm3
    vmovsd  (%rdx,%rax,8), %xmm4

    vaddsd  %xmm0, %xmm1, %xmm5
    vaddsd  %xmm2, %xmm3, %xmm6
    vaddsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdi,%rax,8)

    incq    %rcx
    jmp     .LB_scalar_loop

.LB_next_i:
    incq    %r8
    jmp     .LB_row_loop

.LB_done:

    # ---- A = stencil(B) ----
    movq    $1, %r8             # i = 1
.LA_row_loop:
    cmpq    %rbx, %r8
    jge     .LA_done

    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %rsi # B[i]
    leaq    (%r14,%rax,8), %rdi # A[i]

    movq    %r8, %rcx
    decq    %rcx
    imulq   %r13, %rcx
    leaq    (%r15,%rcx,8), %r11 # B[i-1]

    leaq    (%rsi,%r10), %rdx   # B[i+1]

    movq    $1, %rcx            # j = 1
    movq    %rbx, %rax
    subq    $3, %rax
    cmpq    %rax, %rcx
    jg      .LA_scalar_start

.LA_vec_loop:
    vmovupd (%rsi,%rcx,8), %ymm0
    vmovupd -8(%rsi,%rcx,8), %ymm1
    vmovupd  8(%rsi,%rcx,8), %ymm2
    vmovupd (%r11,%rcx,8), %ymm3
    vmovupd (%rdx,%rcx,8), %ymm4

    vaddpd  %ymm0, %ymm1, %ymm5
    vaddpd  %ymm2, %ymm3, %ymm6
    vaddpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  %ymm14, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jle     .LA_vec_loop

.LA_scalar_start:
.LA_scalar_loop:
    cmpq    %rbx, %rcx
    jge     .LA_next_i

    movq    %rcx, %rax
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  -8(%rsi,%rax,8), %xmm1
    vmovsd  8(%rsi,%rax,8), %xmm2
    vmovsd  (%r11,%rax,8), %xmm3
    vmovsd  (%rdx,%rax,8), %xmm4

    vaddsd  %xmm0, %xmm1, %xmm5
    vaddsd  %xmm2, %xmm3, %xmm6
    vaddsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdi,%rax,8)

    incq    %rcx
    jmp     .LA_scalar_loop

.LA_next_i:
    incq    %r8
    jmp     .LA_row_loop

.LA_done:
    decq    %r9
    jnz     .Ltloop

.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Ldouble_0p2:
    .double 0.2
