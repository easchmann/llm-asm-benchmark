.section .text
.align 32
.globl jacobi2d
.type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# RDI = tsteps, RSI = n, RDX = A, RCX = B
jacobi2d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15      # tsteps
    movq %rsi, %r14      # n
    movq %rdx, %r13      # A base pointer
    movq %rcx, %r12      # B base pointer

    # Precompute row stride in bytes = n * 8
    movq %r14, %rax
    salq $3, %rax        # rax = n * 8
    movq %rax, %rbx      # rbx = row_stride_bytes

    # Prepare vector constant 0.2 (double)
    vmovsd .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0      # ymm0 = {0.2, 0.2, 0.2, 0.2}

    # Loop over tsteps
    testq %r15, %r15
    jle .Lend_tsteps

.Ltsteps_loop:
    # --- Phase 1: A -> B ---
    # Pointers:
    # rsi = A row i-1 (prev), rdi = A row i (cur), r8 = A row i+1 (next)
    # r9 = B row i (dest)
    movq %r13, %rsi                # A base (row 0)
    movq %r13, %rdi
    addq %rbx, %rdi                # A + row_stride (row 1)
    movq %rdi, %r8
    addq %rbx, %r8                 # A + 2*row_stride (row 2)
    movq %r12, %r9
    addq %rbx, %r9                 # B + row_stride (row 1)

    # Loop over interior rows i = 1 to n-2
    movq %r14, %rax
    subq $2, %rax                  # rax = n-2 (number of interior rows)
    testq %rax, %rax
    jle .Lphase1_done

.Lphase1_row_loop:
    # Process columns j = 1 to n-2 in chunks of 4
    movq %r14, %r10
    subq $2, %r10                  # r10 = n-2 (interior columns count)
    shrq $2, %r10                  # r10 = (n-2)/4 (vector chunks)
    testq %r10, %r10
    jz .Lphase1_scalar

    # Vector loop
    xorl %r11d, %r11d              # chunk index
.Lphase1_vec_loop:
    # Load A[i-1][j:j+3] (top neighbors) - j starts at 1, so offset = (j)*8
    leaq 8(%rsi,%r11,8), %rdx
    vmovupd (%rdx), %ymm1
    # Load A[i][j-1:j+2] (left neighbors) - unaligned
    leaq (%rdi,%r11,8), %rdx       # j*8 offset from row start, so j-1 is at (j*8)-8 = (j-1)*8
    vmovupd (%rdx), %ymm2
    # Load A[i][j:j+3] (center)
    leaq 8(%rdi,%r11,8), %rdx
    vmovupd (%rdx), %ymm3
    # Load A[i][j+1:j+4] (right neighbors) - unaligned
    leaq 16(%rdi,%r11,8), %rdx
    vmovupd (%rdx), %ymm4
    # Load A[i+1][j:j+3] (bottom neighbors)
    leaq 8(%r8,%r11,8), %rdx
    vmovupd (%rdx), %ymm5

    # Sum: top + left + center + right + bottom
    vaddpd %ymm2, %ymm1, %ymm1     # top + left
    vaddpd %ymm3, %ymm1, %ymm1     # + center
    vaddpd %ymm4, %ymm1, %ymm1     # + right
    vaddpd %ymm5, %ymm1, %ymm1     # + bottom

    # Multiply by 0.2
    vmulpd %ymm0, %ymm1, %ymm1

    # Store to B[i][j:j+3]  (j starts at 1)
    leaq 8(%r9,%r11,8), %rdx
    vmovupd %ymm1, (%rdx)

    addq $4, %r11
    decq %r10
    jnz .Lphase1_vec_loop

    # Scalar remainder for columns
    movq %r14, %r10
    subq $2, %r10                  # n-2
    andq $3, %r10                  # remainder count
    testq %r10, %r10
    jz .Lphase1_row_next

    # r11 is at vector endpoint (multiple of 4), column j = 1 + r11*4
.Lphase1_scalar:
    leaq 8(%r9,%r11,8), %r9        # B[i][j] destination pointer
    leaq 8(%rsi,%r11,8), %rsi      # A[i-1][j] (top)
    leaq 8(%rdi,%r11,8), %rdi      # A[i][j]   (center)
    leaq 8(%r8,%r11,8), %r8        # A[i+1][j] (bottom)
    # rdi is now center, so left is -8, right is +8
.Lphase1_scalar_loop:
    # Compute indices
    # A[i-1][j] = rsi[0]
    # A[i][j-1] = rdi[-1]
    # A[i][j]   = rdi[0]
    # A[i][j+1] = rdi[1]
    # A[i+1][j] = r8[0]
    vmovsd (%rsi), %xmm1
    vaddsd -8(%rdi), %xmm1, %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vaddsd 8(%rdi), %xmm1, %xmm1
    vaddsd (%r8), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r9)
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %r8
    addq $8, %r9
    decq %r10
    jnz .Lphase1_scalar_loop

.Lphase1_row_next:
    # Advance row pointers by one row (8*n bytes)
    addq %rbx, %rsi                # rsi was A[i-1], now A[i]
    addq %rbx, %rdi                # rdi was A[i],   now A[i+1]
    addq %rbx, %r8                 # r8  was A[i+1], now A[i+2]
    addq %rbx, %r9                 # r9  was B[i],   now B[i+1]
    decq %rax
    jnz .Lphase1_row_loop

.Lphase1_done:
    # --- Phase 2: B -> A ---
    # Swap roles: src=B, dst=A
    movq %r12, %rsi                # B base (row 0)
    movq %r12, %rdi
    addq %rbx, %rdi                # B row 1
    movq %rdi, %r8
    addq %rbx, %r8                 # B row 2
    movq %r13, %r9
    addq %rbx, %r9                 # A row 1 (dest)

    movq %r14, %rax
    subq $2, %rax                  # interior rows
    testq %rax, %rax
    jle .Lphase2_done

.Lphase2_row_loop:
    movq %r14, %r10
    subq $2, %r10                  # interior cols
    shrq $2, %r10                  # vector chunks
    testq %r10, %r10
    jz .Lphase2_scalar

    xorl %r11d, %r11d
.Lphase2_vec_loop:
    # Load B[i-1][j:j+3] (top neighbors)
    leaq 8(%rsi,%r11,8), %rdx
    vmovupd (%rdx), %ymm1
    # Load B[i][j-1:j+2] (left neighbors)
    leaq (%rdi,%r11,8), %rdx
    vmovupd (%rdx), %ymm2
    # Load B[i][j:j+3] (center)
    leaq 8(%rdi,%r11,8), %rdx
    vmovupd (%rdx), %ymm3
    # Load B[i][j+1:j+4] (right neighbors)
    leaq 16(%rdi,%r11,8), %rdx
    vmovupd (%rdx), %ymm4
    # Load B[i+1][j:j+3] (bottom neighbors)
    leaq 8(%r8,%r11,8), %rdx
    vmovupd (%rdx), %ymm5

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    # Store to A[i][j:j+3]
    leaq 8(%r9,%r11,8), %rdx
    vmovupd %ymm1, (%rdx)

    addq $4, %r11
    decq %r10
    jnz .Lphase2_vec_loop

    movq %r14, %r10
    subq $2, %r10
    andq $3, %r10
    testq %r10, %r10
    jz .Lphase2_row_next

.Lphase2_scalar:
    leaq 8(%r9,%r11,8), %r9        # A[i][j] destination
    leaq 8(%rsi,%r11,8), %rsi      # B[i-1][j] (top)
    leaq 8(%rdi,%r11,8), %rdi      # B[i][j]   (center)
    leaq 8(%r8,%r11,8), %r8        # B[i+1][j] (bottom)
.Lphase2_scalar_loop:
    vmovsd (%rsi), %xmm1
    vaddsd -8(%rdi), %xmm1, %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vaddsd 8(%rdi), %xmm1, %xmm1
    vaddsd (%r8), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r9)
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %r8
    addq $8, %r9
    decq %r10
    jnz .Lphase2_scalar_loop

.Lphase2_row_next:
    addq %rbx, %rsi
    addq %rbx, %rdi
    addq %rbx, %r8
    addq %rbx, %r9
    decq %rax
    jnz .Lphase2_row_loop

.Lphase2_done:
    decq %r15
    jnz .Ltsteps_loop

.Lend_tsteps:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.LC0:
    .quad 0x3fc999999999999a   # double 0.2

.section .text
.size jacobi2d, .-jacobi2d
