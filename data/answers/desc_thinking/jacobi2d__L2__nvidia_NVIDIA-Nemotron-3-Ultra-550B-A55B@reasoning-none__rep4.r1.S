.section .text
.balign 16
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14      # tsteps
    movq %rsi, %r15      # n
    movq %rdx, %r12      # A
    movq %rcx, %r13      # B

    # Precompute constants
    movq $8, %rax        # sizeof(double)
    imulq %r15, %rax     # n * sizeof(double) = row_stride_bytes
    movq %rax, %r8       # row_stride_bytes

    # Broadcast 0.2 to all lanes of YMM registers
    vmovsd .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm10   # ymm10 = 0.2
    vbroadcastsd %xmm0, %ymm11   # ymm11 = 0.2 (spare)

    # Set up loop bounds
    movq %r15, %rax
    subq $2, %rax        # n-2
    movq %rax, %r9       # n_minus_2
    testq %r9, %r9
    jle .L_tsteps_loop_end

.L_tsteps_loop:
    # Process tsteps iterations
    decq %r14
    js .L_tsteps_loop_end

    # ============================================================
    # Step 1: Compute B from A
    # B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j])
    # ============================================================

    movq %r12, %rdi      # src = A
    movq %r13, %rsi      # dst = B

    # Row 1 (i=1): A[i-1] is row 0
    movq %rdi, %rbx      # row_im1 = A + 0 * row_stride
    leaq (%rdi,%r8), %rbp # row_i   = A + 1 * row_stride
    leaq (%rbp,%r8), %r10 # row_ip1 = A + 2 * row_stride
    call .Lprocess_row_scalar_sse2

    # Rows 2 to n-3 (vectorized)
    movq $2, %rcx        # i = 2
.L_vec_rows_loop:
    cmpq %r9, %rcx
    jge .L_last_row

    # row_im1 = A + (i-1)*row_stride
    # row_i   = A + i*row_stride
    # row_ip1 = A + (i+1)*row_stride
    leaq (%r12,%rcx,8), %rax
    imulq %r8, %rax
    subq %r8, %rax
    addq %r12, %rax
    movq %rax, %rbx      # row_im1

    leaq (%r12,%rcx,8), %rax
    imulq %r8, %rax
    addq %r12, %rax
    movq %rax, %rbp      # row_i

    leaq (%r12,%rcx,8), %rax
    imulq %r8, %rax
    addq %r8, %rax
    addq %r12, %rax
    movq %rax, %r10      # row_ip1

    # dst row = B + i*row_stride
    leaq (%r13,%rcx,8), %rax
    imulq %r8, %rax
    addq %r13, %rax
    movq %rax, %rsi

    call .Lprocess_row_avx

    incq %rcx
    jmp .L_vec_rows_loop

.L_last_row:
    # Row n-2 (i = n-2): A[i+1] is row n-1
    movq %r9, %rcx       # i = n-2
    leaq (%r12,%rcx,8), %rax
    imulq %r8, %rax
    subq %r8, %rax
    addq %r12, %rax
    movq %rax, %rbx      # row_im1

    leaq (%r12,%rcx,8), %rax
    imulq %r8, %rax
    addq %r12, %rax
    movq %rax, %rbp      # row_i

    leaq (%r12,%rcx,8), %rax
    imulq %r8, %rax
    addq %r8, %rax
    addq %r12, %rax
    movq %rax, %r10      # row_ip1

    leaq (%r13,%rcx,8), %rax
    imulq %r8, %rax
    addq %r13, %rax
    movq %rax, %rsi

    call .Lprocess_row_scalar_sse2

    # ============================================================
    # Step 2: Compute A from B
    # A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j])
    # ============================================================

    movq %r13, %rdi      # src = B
    movq %r12, %rsi      # dst = A

    # Row 1 (i=1)
    movq %rdi, %rbx      # row_im1 = B + 0 * row_stride
    leaq (%rdi,%r8), %rbp # row_i   = B + 1 * row_stride
    leaq (%rbp,%r8), %r10 # row_ip1 = B + 2 * row_stride
    call .Lprocess_row_scalar_sse2

    # Rows 2 to n-3 (vectorized)
    movq $2, %rcx        # i = 2
.L_vec_rows_loop2:
    cmpq %r9, %rcx
    jge .L_last_row2

    leaq (%r13,%rcx,8), %rax
    imulq %r8, %rax
    subq %r8, %rax
    addq %r13, %rax
    movq %rax, %rbx      # row_im1

    leaq (%r13,%rcx,8), %rax
    imulq %r8, %rax
    addq %r13, %rax
    movq %rax, %rbp      # row_i

    leaq (%r13,%rcx,8), %rax
    imulq %r8, %rax
    addq %r8, %rax
    addq %r13, %rax
    movq %rax, %r10      # row_ip1

    leaq (%r12,%rcx,8), %rax
    imulq %r8, %rax
    addq %r12, %rax
    movq %rax, %rsi

    call .Lprocess_row_avx

    incq %rcx
    jmp .L_vec_rows_loop2

.L_last_row2:
    # Row n-2 (i = n-2)
    movq %r9, %rcx       # i = n-2
    leaq (%r13,%rcx,8), %rax
    imulq %r8, %rax
    subq %r8, %rax
    addq %r13, %rax
    movq %rax, %rbx      # row_im1

    leaq (%r13,%rcx,8), %rax
    imulq %r8, %rax
    addq %r13, %rax
    movq %rax, %rbp      # row_i

    leaq (%r13,%rcx,8), %rax
    imulq %r8, %rax
    addq %r8, %rax
    addq %r13, %rax
    movq %rax, %r10      # row_ip1

    leaq (%r12,%rcx,8), %rax
    imulq %r8, %rax
    addq %r12, %rax
    movq %rax, %rsi

    call .Lprocess_row_scalar_sse2

    jmp .L_tsteps_loop

.L_tsteps_loop_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# ================================================================
# .Lprocess_row_avx: Process one interior row with AVX (4 doubles)
# Input:
#   rbx = row_im1 (source row i-1)
#   rbp = row_i   (source row i)
#   r10 = row_ip1 (source row i+1)
#   rsi = dst row (destination)
#   r8  = row_stride_bytes
#   r9  = n_minus_2 (number of interior columns)
#   ymm10 = 0.2
# ================================================================
.balign 16
.Lprocess_row_avx:
    pushq %rbx
    pushq %rbp
    pushq %r10
    pushq %rsi
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %r9, %r15       # n_minus_2
    movq %rsi, %r14      # dst
    movq %r8, %r13       # row_stride
    movq %r10, %r12      # row_ip1
    movq %rbp, %r11      # row_i
    movq %rbx, %r10      # row_im1

    # Column 1 (j=1) - scalar
    vmovsd (%r11), %xmm0         # center
    vmovsd -8(%r11), %xmm1       # left (border)
    vmovsd 8(%r11), %xmm2        # right
    vmovsd (%r12), %xmm3         # up
    vmovsd (%r10), %xmm4         # down
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd %xmm0, (%r14)

    # Columns 2 to n-3: vectorized by 4
    leaq 16(%r11), %rbp    # row_i + 2*8 (j=2)
    leaq 16(%r10), %rbx    # row_im1 + 16
    leaq 16(%r12), %r10    # row_ip1 + 16
    leaq 16(%r14), %rsi    # dst + 16
    subq $2, %r15          # remaining = n_minus_2 - 2
    jle .Lrow_done_avx

    movq %r15, %rcx
    shrq $2, %rcx          # vector iterations
    testq %rcx, %rcx
    je .Lrow_scalar_tail_avx

.Lrow_vec_loop:
    # Load center (row_i)
    vmovupd (%rbp), %ymm0
    # Load left (row_i - 8)
    vmovupd -8(%rbp), %ymm1
    # Load right (row_i + 8)
    vmovupd 8(%rbp), %ymm2
    # Load up (row_im1)
    vmovupd (%rbx), %ymm3
    # Load down (row_ip1)
    vmovupd (%r10), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm10, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)

    addq $32, %rbp
    addq $32, %rbx
    addq $32, %r10
    addq $32, %rsi
    decq %rcx
    jne .Lrow_vec_loop

.Lrow_scalar_tail_avx:
    # Handle remaining 1-3 columns
    andq $3, %r15
    jz .Lrow_done_avx
    movq %r15, %rcx
.Lrow_scalar_loop_avx:
    vmovsd (%rbp), %xmm0
    vmovsd -8(%rbp), %xmm1
    vmovsd 8(%rbp), %xmm2
    vmovsd (%rbx), %xmm3
    vmovsd (%r10), %xmm4
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    addq $8, %rbp
    addq $8, %rbx
    addq $8, %r10
    addq $8, %rsi
    decq %rcx
    jne .Lrow_scalar_loop_avx

.Lrow_done_avx:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rsi
    popq %r10
    popq %rbp
    popq %rbx
    ret

# ================================================================
# .Lprocess_row_scalar_sse2: Process one interior row with SSE2 (2 doubles)
# Same register convention as AVX version
# ================================================================
.balign 16
.Lprocess_row_scalar_sse2:
    pushq %rbx
    pushq %rbp
    pushq %r10
    pushq %rsi
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %r9, %r15       # n_minus_2
    movq %rsi, %r14      # dst
    movq %r8, %r13       # row_stride
    movq %r10, %r12      # row_ip1
    movq %rbp, %r11      # row_i
    movq %rbx, %r10      # row_im1

    # Column 1 (j=1)
    vmovsd (%r11), %xmm0
    vmovsd -8(%r11), %xmm1
    vmovsd 8(%r11), %xmm2
    vmovsd (%r12), %xmm3
    vmovsd (%r10), %xmm4
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd %xmm0, (%r14)

    # Columns 2 to n-3: vectorized by 2 (SSE)
    leaq 16(%r11), %rbp
    leaq 16(%r10), %rbx
    leaq 16(%r12), %r10
    leaq 16(%r14), %rsi
    subq $2, %r15
    jle .Lrow_done_sse

    movq %r15, %rcx
    shrq $1, %rcx        # SSE iterations (2 doubles)
    testq %rcx, %rcx
    je .Lrow_scalar_tail_sse

.Lrow_vec_loop_sse:
    vmovupd (%rbp), %xmm0
    vmovupd -8(%rbp), %xmm1
    vmovupd 8(%rbp), %xmm2
    vmovupd (%rbx), %xmm3
    vmovupd (%r10), %xmm4

    vaddpd %xmm1, %xmm0, %xmm0
    vaddpd %xmm2, %xmm0, %xmm0
    vaddpd %xmm3, %xmm0, %xmm0
    vaddpd %xmm4, %xmm0, %xmm0
    vmulpd %xmm10, %xmm0, %xmm0
    vmovupd %xmm0, (%rsi)

    addq $16, %rbp
    addq $16, %rbx
    addq $16, %r10
    addq $16, %rsi
    decq %rcx
    jne .Lrow_vec_loop_sse

.Lrow_scalar_tail_sse:
    testb $1, %r15b
    jz .Lrow_done_sse
    vmovsd (%rbp), %xmm0
    vmovsd -8(%rbp), %xmm1
    vmovsd 8(%rbp), %xmm2
    vmovsd (%rbx), %xmm3
    vmovsd (%r10), %xmm4
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)

.Lrow_done_sse:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rsi
    popq %r10
    popq %rbp
    popq %rbx
    ret

.section .rodata
.balign 8
.LC0:
    .long 0x9999999a
    .long 0x3fc
    # 0.2 as double: 0x3FC999999999999A

.section .text
.size jacobi2d, . - jacobi2d

