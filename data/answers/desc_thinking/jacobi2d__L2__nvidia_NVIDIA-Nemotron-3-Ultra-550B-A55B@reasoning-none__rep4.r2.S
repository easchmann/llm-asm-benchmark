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

    # Precompute row_stride_bytes = n * sizeof(double)
    movq $8, %rax
    imulq %r15, %rax
    movq %rax, %r8       # row_stride_bytes in r8

    # Broadcast 0.2 to ymm10
    vmovsd .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm10

    # n_minus_2 = n - 2 (number of interior rows/columns)
    movq %r15, %rax
    subq $2, %rax
    movq %rax, %r9       # r9 = n_minus_2
    testq %r9, %r9
    jle .L_tsteps_done   # n < 3 should not happen per spec, but safe

.L_tsteps_loop:
    # ---- Step 1: Compute B from A ----
    # src = A (%r12), dst = B (%r13)
    call .Lcompute_step

    # ---- Step 2: Compute A from B ----
    # src = B (%r13), dst = A (%r12)
    movq %r13, %rdi
    movq %r12, %rsi
    call .Lcompute_step

    decq %r14
    jnz .L_tsteps_loop

.L_tsteps_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# ------------------------------------------------------------
# .Lcompute_step: Perform one Jacobi step: dst = 0.2 * (src + neighbors)
# Input:
#   rdi = src base pointer (A or B)
#   rsi = dst base pointer (B or A)
#   r8  = row_stride_bytes
#   r9  = n_minus_2
#   ymm10 = 0.2
# Preserves: r8, r9, r10, r11, r12, r13, r14, r15, rdi, rsi
# Clobbers: rax, rcx, rdx, rbx, rbp, ymm0-ymm9
# ------------------------------------------------------------
.balign 16
.Lcompute_step:
    pushq %rbx
    pushq %rbp
    pushq %r10
    pushq %r11
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14      # src_base
    movq %rsi, %r15      # dst_base
    movq %r9, %r13       # n_minus_2

    # Process first interior row (i = 1)
    # row_im1 = src + 0 * stride
    # row_i   = src + 1 * stride
    # row_ip1 = src + 2 * stride
    movq %r14, %rbx              # row_im1
    leaq (%r14,%r8), %rbp        # row_i
    leaq (%rbp,%r8), %r10        # row_ip1
    leaq (%r15,%r8), %rsi        # dst row (i=1)
    call .Lprocess_row

    # Process middle rows i = 2 .. n-3 (vectorized)
    movq $2, %rcx                # i = 2
.L_mid_rows_loop:
    cmpq %r13, %rcx
    jge .L_last_row

    # row_im1 = src + (i-1)*stride
    leaq (%r14,%rcx,8), %rax
    imulq %r8, %rax
    subq %r8, %rax
    addq %r14, %rax
    movq %rax, %rbx

    # row_i = src + i*stride
    leaq (%r14,%rcx,8), %rax
    imulq %r8, %rax
    addq %r14, %rax
    movq %rax, %rbp

    # row_ip1 = src + (i+1)*stride
    leaq (%r14,%rcx,8), %rax
    imulq %r8, %rax
    addq %r8, %rax
    addq %r14, %rax
    movq %rax, %r10

    # dst row = dst_base + i*stride
    leaq (%r15,%rcx,8), %rax
    imulq %r8, %rax
    addq %r15, %rax
    movq %rax, %rsi

    call .Lprocess_row

    incq %rcx
    jmp .L_mid_rows_loop

.L_last_row:
    # Process last interior row (i = n-2)
    movq %r13, %rcx              # i = n-2

    # row_im1 = src + (n-3)*stride
    leaq (%r14,%rcx,8), %rax
    imulq %r8, %rax
    subq %r8, %rax
    addq %r14, %rax
    movq %rax, %rbx

    # row_i = src + (n-2)*stride
    leaq (%r14,%rcx,8), %rax
    imulq %r8, %rax
    addq %r14, %rax
    movq %rax, %rbp

    # row_ip1 = src + (n-1)*stride
    leaq (%r14,%rcx,8), %rax
    imulq %r8, %rax
    addq %r8, %rax
    addq %r14, %rax
    movq %rax, %r10

    # dst row = dst_base + (n-2)*stride
    leaq (%r15,%rcx,8), %rax
    imulq %r8, %rax
    addq %r15, %rax
    movq %rax, %rsi

    call .Lprocess_row

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %r11
    popq %r10
    popq %rbp
    popq %rbx
    ret

# ------------------------------------------------------------
# .Lprocess_row: Process one interior row
# Input:
#   rbx = row_im1 (source row i-1)
#   rbp = row_i   (source row i)
#   r10 = row_ip1 (source row i+1)
#   rsi = dst row (destination)
#   r8  = row_stride_bytes (unused here but preserved)
#   r13 = n_minus_2 (number of interior columns)
#   ymm10 = 0.2
# ------------------------------------------------------------
.balign 16
.Lprocess_row:
    pushq %rbx
    pushq %rbp
    pushq %r10
    pushq %rsi
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %r13, %r15       # n_minus_2
    movq %rsi, %r14       # dst
    movq %r10, %r12       # row_ip1
    movq %rbp, %r11       # row_i
    movq %rbx, %r10       # row_im1

    # Column j=1 (first interior column, left neighbor is border)
    vmovsd (%r11), %xmm0          # center
    vmovsd -8(%r11), %xmm1        # left (border)
    vmovsd 8(%r11), %xmm2         # right
    vmovsd (%r12), %xmm3          # up
    vmovsd (%r10), %xmm4          # down
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd %xmm0, (%r14)

    # Columns j=2 .. n-3: vectorized by 4 (AVX)
    leaq 16(%r11), %rbp           # row_i + 2*8 (j=2)
    leaq 16(%r10), %rbx           # row_im1 + 16
    leaq 16(%r12), %r10           # row_ip1 + 16
    leaq 16(%r14), %rsi           # dst + 16
    subq $2, %r15                 # remaining = n_minus_2 - 2
    jle .Lrow_done

    movq %r15, %rcx
    shrq $2, %rcx                 # vector iterations (4 doubles each)
    testq %rcx, %rcx
    je .Lrow_scalar_tail

.Lrow_vec_loop:
    # Load center, left, right from row_i
    vmovupd (%rbp), %ymm0         # center
    vmovupd -8(%rbp), %ymm1       # left (shifted -1)
    vmovupd 8(%rbp), %ymm2        # right (shifted +1)
    # Load up from row_im1, down from row_ip1
    vmovupd (%rbx), %ymm3         # up
    vmovupd (%r10), %ymm4         # down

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

.Lrow_scalar_tail:
    andq $3, %r15                 # remaining 0-3 columns
    jz .Lrow_done
    movq %r15, %rcx
.Lrow_scalar_loop:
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
    jne .Lrow_scalar_loop

.Lrow_done:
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
