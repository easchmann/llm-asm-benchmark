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

    # Prepare constants
    movsd   .Ldouble_0p2(%rip), %xmm15   # 0.2
    vbroadcastsd %xmm15, %ymm14        # ymm14 = 0.2 replicated

    # n_minus_1 = n - 1
    movq    %r13, %rbx
    decq    %rbx                # n-1

    # row_size_bytes = n * 8
    leaq    (,%r13,8), %r10     # r10 = n*8 (bytes per row)

    # total_iterations = tsteps
    movq    %r12, %r9
    testq   %r9, %r9
    jz      .Lend

.Ltloop:
    # ---- B = stencil(A) ----
    # for i = 1 .. n-2
    movq    $1, %r8             # i
.LB_row_loop:
    cmpq    %rbx, %r8
    jge     .LB_done

    # compute base indices
    movq    %r8, %rax
    imulq   %r13, %rax          # i*n
    leaq    (%r14,%rax,8), %rsi # row A[i]
    leaq    (%r15,%rax,8), %rdi # row B[i]

    # north = A[(i-1)*n]
    movq    %r8, %rcx
    decq    %rcx
    imulq   %r13, %rcx
    leaq    (%r14,%rcx,8), %r11 # A[i-1]

    # south = A[(i+1)*n]
    leaq    (%rsi,%r10), %rdx   # A[i+1] (since rsi already has A[i] + offset)

    # j loop, vectorized by 4 doubles
    movq    $1, %rcx            # j
.LB_inner:
    cmpq    %rbx, %rcx
    jge     .LB_next_i

    # Load current, left, right, north, south for 4 elements
    vmovupd (%rsi,%rcx,8), %ymm0        # A[i][j .. j+3]
    vmovupd -8(%rsi,%rcx,8), %ymm1      # A[i][j-1 .. j+2]
    vmovupd  8(%rsi,%rcx,8), %ymm2      # A[i][j+1 .. j+4]
    vmovupd (%r11,%rcx,8), %ymm3        # A[i-1][j .. j+3]
    vmovupd (%rdx,%rcx,8), %ymm4        # A[i+1][j .. j+3]

    vaddpd  %ymm0, %ymm1, %ymm5
    vaddpd  %ymm2, %ymm3, %ymm6
    vaddpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  %ymm14, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rcx,8)        # B[i][j .. j+3]

    addq    $4, %rcx
    jmp     .LB_inner

.LB_next_i:
    incq    %r8
    jmp     .LB_row_loop

.LB_done:

    # ---- A = stencil(B) ----
    movq    $1, %r8             # i
.LA_row_loop:
    cmpq    %rbx, %r8
    jge     .LA_done

    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %rsi # B[i]
    leaq    (%r14,%rax,8), %rdi # A[i]

    # north B[(i-1)*n]
    movq    %r8, %rcx
    decq    %rcx
    imulq   %r13, %rcx
    leaq    (%r15,%rcx,8), %r11

    # south B[(i+1)*n]
    leaq    (%rsi,%r10), %rdx

    movq    $1, %rcx            # j
.LA_inner:
    cmpq    %rbx, %rcx
    jge     .LA_next_i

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
    jmp     .LA_inner

.LA_next_i:
    incq    %r8
    jmp     .LA_row_loop

.LA_done:
    decq    %r9                 # tsteps--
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
    .size jacobi2d, .-jacobi2d
