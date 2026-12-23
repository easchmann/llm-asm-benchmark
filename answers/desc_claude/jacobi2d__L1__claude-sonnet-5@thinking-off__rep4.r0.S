# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# repeat tsteps times:
#   for interior (i,j): B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
#   for interior (i,j): A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])

    .text
    .globl jacobi2d
    .type jacobi2d,@function

jacobi2d:
    # Save args into stable registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp        # keep 16-byte alignment (6 pushes = even, +8 = aligned)

    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rdi, %r15      # r15 = tsteps
    movq    %rsi, %r14      # r14 = n
    movq    %rdx, %r12      # r12 = A pointer
    movq    %rcx, %r13      # r13 = B pointer

    # constant 0.2
    movsd   .Lc02(%rip), %xmm15
    vbroadcastsd .Lc02(%rip), %ymm14

    leaq    -2(%r14), %rax   # number of interior rows/cols count helper
    # loop bound for j: j from 1 to n-2 inclusive

.Ltstep_loop:
    testq   %r15, %r15
    jle     .Ldone

    # ---- Pass 1: compute B from A ----
    movq    $1, %r8          # i = 1
.Lrow1_loop:
    movq    %r14, %r9
    subq    $2, %r9
    cmpq    %r9, %r8         # i <= n-2 ?
    jg      .Lrow1_done

    # row pointers
    movq    %r8, %rax
    imulq   %r14, %rax       # i*n
    leaq    (%r12,%rax,8), %rbx   # A + i*n  -> current row base
    leaq    (%r13,%rax,8), %rbp   # B + i*n  -> current row base (dest)

    movq    %r14, %rcx
    imulq   $8, %rcx          # n*8 bytes stride
    leaq    (%rbx,%rcx), %r10     # A + (i+1)*n  (row below)
    leaq    (%rbx), %r11
    subq    %rcx, %r11            # A + (i-1)*n  (row above)

    movq    $1, %rdx          # j = 1
    movq    %r14, %rsi
    subq    $2, %rsi          # jmax = n-2

    # vectorized width 4 (AVX), process while j+3 <= jmax
.Lcol1_vec:
    leaq    3(%rdx), %rax
    cmpq    %rsi, %rax
    jg      .Lcol1_scalar

    # load A[i][j..j+3]
    vmovupd (%rbx,%rdx,8), %ymm0
    # A[i][j-1..j+2]
    leaq    -1(%rdx), %rax
    vmovupd (%rbx,%rax,8), %ymm1
    # A[i][j+1..j+4]
    leaq    1(%rdx), %rax
    vmovupd (%rbx,%rax,8), %ymm2
    # A[i+1][j..j+3]
    vmovupd (%r10,%rdx,8), %ymm3
    # A[i-1][j..j+3]
    vmovupd (%r11,%rdx,8), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0

    vmovupd %ymm0, (%rbp,%rdx,8)

    addq    $4, %rdx
    jmp     .Lcol1_vec

.Lcol1_scalar:
    cmpq    %rsi, %rdx
    jg      .Lrow1_next

    movsd   (%rbx,%rdx,8), %xmm0      # A[i][j]
    leaq    -1(%rdx), %rax
    movsd   (%rbx,%rax,8), %xmm1      # A[i][j-1]
    addsd   %xmm1, %xmm0
    leaq    1(%rdx), %rax
    movsd   (%rbx,%rax,8), %xmm1      # A[i][j+1]
    addsd   %xmm1, %xmm0
    movsd   (%r10,%rdx,8), %xmm1      # A[i+1][j]
    addsd   %xmm1, %xmm0
    movsd   (%r11,%rdx,8), %xmm1      # A[i-1][j]
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rbp,%rdx,8)

    incq    %rdx
    jmp     .Lcol1_scalar

.Lrow1_next:
    incq    %r8
    jmp     .Lrow1_loop
.Lrow1_done:

    # ---- Pass 2: compute A from B ----
    movq    $1, %r8
.Lrow2_loop:
    movq    %r14, %r9
    subq    $2, %r9
    cmpq    %r9, %r8
    jg      .Lrow2_done

    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%r13,%rax,8), %rbx   # B + i*n
    leaq    (%r12,%rax,8), %rbp   # A + i*n (dest)

    movq    %r14, %rcx
    imulq   $8, %rcx
    leaq    (%rbx,%rcx), %r10     # B + (i+1)*n
    leaq    (%rbx), %r11
    subq    %rcx, %r11            # B + (i-1)*n

    movq    $1, %rdx
    movq    %r14, %rsi
    subq    $2, %rsi

.Lcol2_vec:
    leaq    3(%rdx), %rax
    cmpq    %rsi, %rax
    jg      .Lcol2_scalar

    vmovupd (%rbx,%rdx,8), %ymm0
    leaq    -1(%rdx), %rax
    vmovupd (%rbx,%rax,8), %ymm1
    leaq    1(%rdx), %rax
    vmovupd (%rbx,%rax,8), %ymm2
    vmovupd (%r10,%rdx,8), %ymm3
    vmovupd (%r11,%rdx,8), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0

    vmovupd %ymm0, (%rbp,%rdx,8)

    addq    $4, %rdx
    jmp     .Lcol2_vec

.Lcol2_scalar:
    cmpq    %rsi, %rdx
    jg      .Lrow2_next

    movsd   (%rbx,%rdx,8), %xmm0
    leaq    -1(%rdx), %rax
    movsd   (%rbx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    leaq    1(%rdx), %rax
    movsd   (%rbx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%r10,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%r11,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rbp,%rdx,8)

    incq    %rdx
    jmp     .Lcol2_scalar

.Lrow2_next:
    incq    %r8
    jmp     .Lrow2_loop
.Lrow2_done:

    decq    %r15
    jmp     .Ltstep_loop

.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc02:
    .double 0.2
