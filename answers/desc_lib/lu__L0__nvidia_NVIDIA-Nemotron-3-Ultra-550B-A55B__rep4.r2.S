.section .rodata
.align 16
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl lu
.type lu, @function
lu:
    # Prologue: save callee-saved registers and align stack
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # 16-byte stack alignment

    # Arguments: rdi=n, rsi=A, rdx=ipiv
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = A (base)
    movq %rdx, %r14        # r14 = ipiv
    xorq %rax, %rax        # info = 0
    xorq %r15, %r15        # k = 0
    xorq %rdi, %rdi        # rdi = k*8 = 0

    # stride = n * 8 (bytes per row)
    movq %r12, %r10
    shlq $3, %r10          # %r10 = n*8
    movq %r13, %r9         # row_k = A (row 0)

.L_outer:
    cmpq %r15, %r12
    jge .L_done            # if k >= n, done

    # ----- Pivot search: find row p with max |A[i*n+k]| for i=k..n-1 -----
    vmovsd (%r9, %rdi), %xmm0          # A[k*n+k]
    vandpd abs_mask(%rip), %xmm0, %xmm0   # |A[k*n+k]|
    movq %r15, %rbx                       # p = k
    # Initialize row_i for i = k+1
    leaq (%r9, %r10), %r11                # row_i = row_k + stride
    movq %r15, %r8
    incq %r8                              # i = k+1

.L_pivot_loop:
    cmpq %r8, %r12
    jge .L_pivot_done
    vmovsd (%r11, %rdi), %xmm1         # A[i*n+k]
    vandpd abs_mask(%rip), %xmm1, %xmm1   # |A[i*n+k]|
    vucomisd %xmm0, %xmm1                 # compare max (xmm0) with current (xmm1)
    jbe .L_not_greater                    # if current <= max, skip
    vmovsd %xmm1, %xmm0                   # new max
    movq %r8, %rbx                        # p = i
.L_not_greater:
    addq %r10, %r11                       # row_i += stride
    incq %r8
    jmp .L_pivot_loop

.L_pivot_done:
    # Store pivot index in ipiv[k]
    movq %rbx, (%r14, %r15, 8)

    # Check if pivot element is zero
    # Compute row_p = A + p * stride
    movq %rbx, %r11
    imulq %r10, %r11
    addq %r13, %r11                       # %r11 = row_p
    # Compute address of pivot element: row_p + k*8
    leaq (%r11, %rdi), %rsi
    vmovsd (%rsi), %xmm1                  # A[p*n+k] (original value)
    vxorpd %xmm2, %xmm2, %xmm2            # zero
    vucomisd %xmm2, %xmm1
    je .L_zero_pivot

    # ----- Non-zero pivot -----
    # Swap rows k and p if p != k
    cmpq %rbx, %r15
    je .L_no_swap

    # Vectorized row swap (4 doubles per iteration)
    xorq %r8, %r8                         # j = 0
.L_swap_vec:
    leaq 4(%r8), %rdx
    cmpq %rdx, %r12
    jg .L_swap_vec_done
    vmovupd (%r9, %r8, 8), %ymm0          # load 4 from row_k
    vmovupd (%r11, %r8, 8), %ymm1         # load 4 from row_p
    vmovupd %ymm1, (%r9, %r8, 8)          # store to row_k
    vmovupd %ymm0, (%r11, %r8, 8)         # store to row_p
    addq $4, %r8
    jmp .L_swap_vec
.L_swap_vec_done:
    # Scalar tail for remaining columns
.L_swap_scalar:
    cmpq %r8, %r12
    jge .L_swap_done
    vmovsd (%r9, %r8, 8), %xmm0
    vmovsd (%r11, %r8, 8), %xmm1
    vmovsd %xmm1, (%r9, %r8, 8)
    vmovsd %xmm0, (%r11, %r8, 8)
    incq %r8
    jmp .L_swap_scalar
.L_swap_done:

.L_no_swap:
    # Scale column below pivot: A[i*n+k] /= A[k*n+k] for i=k+1..n-1
    vmovsd (%r9, %rdi), %xmm2          # divisor = A[k*n+k]
    # Initialize row_i for i = k+1
    leaq (%r9, %r10), %r11                # row_i = row_k + stride
    movq %r15, %r8
    incq %r8                              # i = k+1
.L_scale_loop:
    cmpq %r8, %r12
    jge .L_scale_done
    # Compute address of element: row_i + k*8
    leaq (%r11, %rdi), %rsi
    vmovsd (%rsi), %xmm1                  # A[i*n+k]
    vdivsd %xmm2, %xmm1, %xmm1            # xmm1 /= divisor
    vmovsd %xmm1, (%rsi)                  # store back
    addq %r10, %r11                       # row_i += stride
    incq %r8
    jmp .L_scale_loop
.L_scale_done:
    jmp .L_trailing_update

.L_zero_pivot:
    # If info == 0, set info = k+1
    testq %rax, %rax
    jnz .L_trailing_update
    leaq 1(%r15), %rax                    # info = k+1

.L_trailing_update:
    # Rank-1 update: A[i*n+j] -= A[i*n+k] * A[k*n+j] for i=k+1..n-1, j=k+1..n-1
    # Initialize row_i for i = k+1
    leaq (%r9, %r10), %r11                # row_i = row_k + stride
    movq %r15, %r8
    incq %r8                              # i = k+1
.L_trailing_i_loop:
    cmpq %r8, %r12
    jge .L_trailing_done
    # Load factor = A[i*n+k]
    leaq (%r11, %rdi), %rsi
    vmovsd (%rsi), %xmm3                  # factor = A[i*n+k]
    vbroadcastsd %xmm3, %ymm3             # broadcast factor to ymm3

    # Vectorized inner loop over j (4 doubles per iteration)
    leaq 1(%r15), %rdx                    # j = k+1
.L_trailing_j_vec:
    leaq 4(%rdx), %rcx
    cmpq %rcx, %r12
    jg .L_trailing_j_vec_done
    vmovupd (%r9, %rdx, 8), %ymm0         # load A[k*n+j..j+3]
    vmovupd (%r11, %rdx, 8), %ymm1        # load A[i*n+j..j+3]
    vmulpd %ymm3, %ymm0, %ymm0            # ymm0 = factor * A[k*n+j..]
    vsubpd %ymm0, %ymm1, %ymm1            # ymm1 -= ymm0
    vmovupd %ymm1, (%r11, %rdx, 8)        # store back
    addq $4, %rdx
    jmp .L_trailing_j_vec
.L_trailing_j_vec_done:
    # Scalar tail for remaining columns
.L_trailing_j_scalar:
    cmpq %rdx, %r12
    jge .L_trailing_j_done
    vmovsd (%r9, %rdx, 8), %xmm0          # A[k*n+j]
    vmovsd (%r11, %rdx, 8), %xmm1         # A[i*n+j]
    vmulsd %xmm3, %xmm0, %xmm0            # factor * A[k*n+j]
    vsubsd %xmm0, %xmm1, %xmm1            # A[i*n+j] -= ...
    vmovsd %xmm1, (%r11, %rdx, 8)         # store back
    incq %rdx
    jmp .L_trailing_j_scalar
.L_trailing_j_done:

    addq %r10, %r11                       # row_i += stride
    incq %r8
    jmp .L_trailing_i_loop
.L_trailing_done:

    # Next k
    incq %r15
    addq $8, %rdi                         # k*8 += 8
    addq %r10, %r9                        # row_k += stride
    jmp .L_outer

.L_done:
    # Epilogue
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size lu, .-lu
