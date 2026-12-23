    .text
    .globl jacobi2d
    .type jacobi2d, @function

/*
    void jacobi2d(long tsteps, long n, double *A, double *B)
    rdi = tsteps
    rsi = n
    rdx = A
    rcx = B
*/

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r12          # tsteps
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # B

    # Compute stride (row length) = n * 8 bytes
    mov     %r13, %rax
    shl     $3, %rax            # *8
    mov     %rax, %r11          # row_stride

    # Loop over tsteps
    mov     $0, %r10            # tstep counter
.Ltstep_loop:
    cmp     %r12, %r10
    jge     .Ldone

    # --- Step 1: Compute B from A ---
    # for i = 1 to n-2
    mov     $1, %r8             # i
.Li_loop1:
    cmp     %r13, %r8
    jge     .Lend_i1
    # for j = 1 to n-2, process 4 elements at a time
    mov     $1, %r9             # j
.Lj_loop1:
    lea     -1(%r13), %rax      # n-1
    cmp     %rax, %r9
    jge     .Lend_j1

    # Remaining elements count
    sub     %r9, %rax           # n-1 - j
    cmp     $4, %rax
    jl      .Lscalar_b

    # Vectorized: 4 elements
    # B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    imul    %r11, %r8, %rax     # i * row_stride
    add     %r9, %rax           # + j, points to A[i][j] (double scale)
    lea     (%r14,%rax,8), %rbx # A[i][j] address

    vmovupd (%rbx), %ymm0       # A[i][j..j+3]
    vmovupd -8(%rbx), %ymm1     # A[i][j-1..j+2]
    vmovupd 8(%rbx), %ymm2      # A[i][j+1..j+4]
    vmovupd (%rbx,%r11), %ymm3  # A[i+1][j..j+3]
    vmovupd (%rbx,%r11,1), %ymm4 # just for clarity, but above is correct
    sub     %r11, %rbx
    vmovupd (%rbx), %ymm5       # A[i-1][j..j+3]
    add     %r11, %rbx

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm0, %ymm0

    vmulpd  .Lconst_2, %ymm0, %ymm0   # 0.2 * sum

    # Store to B[i][j]
    imul    %r11, %r8, %rax
    add     %r9, %rax
    lea     (%r15,%rax,8), %rbx
    vmovupd %ymm0, (%rbx)

    add     $4, %r9
    jmp     .Lj_loop1

.Lscalar_b:
    # Scalar remainder
    imul    %r11, %r8, %rax
    add     %r9, %rax
    lea     (%r14,%rax,8), %rbx
    vmovsd  (%rbx), %xmm0
    vmovsd  -8(%rbx), %xmm1
    vmovsd  8(%rbx), %xmm2
    vmovsd  (%rbx,%r11), %xmm3
    sub     %r11, %rbx
    vmovsd  (%rbx), %xmm4
    add     %r11, %rbx
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  .Lconst_2s, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0

    imul    %r11, %r8, %rax
    add     %r9, %rax
    lea     (%r15,%rax,8), %rbx
    vmovsd  %xmm0, (%rbx)

    inc     %r9
    jmp     .Lj_loop1

.Lend_j1:
    inc     %r8
    jmp     .Li_loop1
.Lend_i1:

    # --- Step 2: Compute A from B ---
    mov     $1, %r8             # i
.Li_loop2:
    cmp     %r13, %r8
    jge     .Lend_i2
    mov     $1, %r9             # j
.Lj_loop2:
    lea     -1(%r13), %rax
    cmp     %rax, %r9
    jge     .Lend_j2

    sub     %r9, %rax
    cmp     $4, %rax
    jl      .Lscalar_a

    # Vectorized: 4 elements
    imul    %r11, %r8, %rax
    add     %r9, %rax
    lea     (%r15,%rax,8), %rbx # B[i][j]

    vmovupd (%rbx), %ymm0
    vmovupd -8(%rbx), %ymm1
    vmovupd 8(%rbx), %ymm2
    vmovupd (%rbx,%r11), %ymm3
    sub     %r11, %rbx
    vmovupd (%rbx), %ymm4
    add     %r11, %rbx

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    vmulpd  .Lconst_2, %ymm0, %ymm0

    imul    %r11, %r8, %rax
    add     %r9, %rax
    lea     (%r14,%rax,8), %rbx
    vmovupd %ymm0, (%rbx)

    add     $4, %r9
    jmp     .Lj_loop2

.Lscalar_a:
    imul    %r11, %r8, %rax
    add     %r9, %rax
    lea     (%r15,%rax,8), %rbx
    vmovsd  (%rbx), %xmm0
    vmovsd  -8(%rbx), %xmm1
    vmovsd  8(%rbx), %xmm2
    vmovsd  (%rbx,%r11), %xmm3
    sub     %r11, %rbx
    vmovsd  (%rbx), %xmm4
    add     %r11, %rbx
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  .Lconst_2s, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0

    imul    %r11, %r8, %rax
    add     %r9, %rax
    lea     (%r14,%rax,8), %rbx
    vmovsd  %xmm0, (%rbx)

    inc     %r9
    jmp     .Lj_loop2

.Lend_j2:
    inc     %r8
    jmp     .Li_loop2
.Lend_i2:

    inc     %r10
    jmp     .Ltstep_loop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align 32
.Lconst_2:
    .double 0.2, 0.2, 0.2, 0.2
    .align 8
.Lconst_2s:
    .double 0.2

    .size jacobi2d, .-jacobi2d
