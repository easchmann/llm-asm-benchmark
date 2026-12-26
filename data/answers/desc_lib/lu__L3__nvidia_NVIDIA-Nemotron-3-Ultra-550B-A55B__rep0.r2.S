.section .text
.globl lu
.type lu, @function
lu:
    # Prologue: save callee-saved registers and allocate stack slot for first_zero_pivot
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # stack slot for first_zero_pivot
    movq    $-1, (%rsp)         # initialize to -1 (none found)

    # Arguments: rdi = n, rsi = A, rdx = ipiv
    movq    %rdi, %rbp          # n
    movq    %rsi, %r12          # A base
    movq    %rdx, %r13          # ipiv base

    # stride = n * 8 (bytes per row)
    movq    %rbp, %r15
    shlq    $3, %r15            # r15 = n*8

    # row_k_ptr = A (for k=0)
    movq    %r12, %r14

    # k = 0
    xorq    %rbx, %rbx

    # Prepare absolute value mask (clear sign bit) in xmm7
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm7

.Louter_loop:
    cmpq    %rbx, %rbp
    jge     .Ldone              # if k >= n, done

    # ---------------------------------------------------------
    # Pivot search in column k, rows k..n-1
    # ---------------------------------------------------------
    movq    %r14, %r8           # row_i_ptr = row_k_ptr
    movq    %rbx, %r10          # p = k
    movq    %rbx, %r11          # i = k

    # Load A[k][k] into xmm0 and take absolute value
    movsd   (%r14, %rbx, 8), %xmm0
    andpd   %xmm7, %xmm0        # |A[k][k]|

.Lpivot_loop:
    incq    %r11                # i++
    cmpq    %r11, %rbp
    jge     .Lpivot_done        # if i >= n, done

    addq    %r15, %r8           # next row
    movsd   (%r8, %rbx, 8), %xmm1   # A[i][k]
    andpd   %xmm7, %xmm1        # |A[i][k]|
    ucomisd %xmm0, %xmm1        # compare max (xmm0) with new (xmm1) -> flags for xmm1 - xmm0
    jbe     .Lpivot_loop        # if new <= max, continue

    # New maximum found
    movapd  %xmm1, %xmm0
    movq    %r11, %r10          # p = i
    jmp     .Lpivot_loop

.Lpivot_done:
    # Store pivot index in ipiv[k]
    movq    %r10, (%r13, %rbx, 8)

    # Check if max absolute value is zero
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lzero_pivot_column # if max == 0, skip swap/divide/update

    # ---------------------------------------------------------
    # Swap rows k and p if p != k
    # ---------------------------------------------------------
    cmpq    %r10, %rbx
    je      .Lno_swap

    # Compute row_p_ptr = A + p * stride
    movq    %r10, %rax
    imulq   %r15, %rax
    addq    %r12, %rax
    movq    %rax, %r8           # r8 = row_p_ptr

    # Swap rows r14 (row k) and r8 (row p) over n elements (stride bytes)
    xorq    %rcx, %rcx          # byte offset
    movq    %r15, %rax          # total bytes = n*8

.Lswap_vec_loop:
    cmpq    %rax, %rcx
    jge     .Lswap_scalar_loop
    leaq    32(%rcx), %rdx
    cmpq    %rdx, %rax
    jl      .Lswap_scalar_loop  # less than 32 bytes left

    vmovupd (%r14, %rcx), %ymm0
    vmovupd (%r8, %rcx),  %ymm1
    vmovupd %ymm0, (%r8, %rcx)
    vmovupd %ymm1, (%r14, %rcx)
    addq    $32, %rcx
    jmp     .Lswap_vec_loop

.Lswap_scalar_loop:
    cmpq    %rax, %rcx
    jge     .Lswap_done
    movsd   (%r14, %rcx), %xmm0
    movsd   (%r8, %rcx),  %xmm1
    movsd   %xmm0, (%r8, %rcx)
    movsd   %xmm1, (%r14, %rcx)
    addq    $8, %rcx
    jmp     .Lswap_scalar_loop

.Lswap_done:

.Lno_swap:
    # ---------------------------------------------------------
    # Divide column k below diagonal by pivot A[k][k]
    # ---------------------------------------------------------
    movsd   (%r14, %rbx, 8), %xmm0    # pivot value (already non-zero)
    leaq    (%r14, %r15), %r8       # row_i_ptr = row k+1
    movq    %rbx, %r11
    incq    %r11                    # i = k+1

.Ldiv_loop:
    cmpq    %r11, %rbp
    jge     .Ldiv_done
    movsd   (%r8, %rbx, 8), %xmm1     # A[i][k]
    divsd   %xmm0, %xmm1            # A[i][k] /= pivot
    movsd   %xmm1, (%r8, %rbx, 8)
    addq    %r15, %r8
    incq    %r11
    jmp     .Ldiv_loop

.Ldiv_done:
    # ---------------------------------------------------------
    # Rank-1 update: A[i][j] -= A[i][k] * A[k][j] for i,k+1..n-1, j,k+1..n-1
    # ---------------------------------------------------------
    # row_k update pointer (columns k+1 .. n-1)
    leaq    8(%r14, %rbx, 8), %r8   # row_k + (k+1)*8
    # row_i base pointer (row k+1)
    leaq    (%r14, %r15), %r10
    movq    %rbx, %r11
    incq    %r11                    # i = k+1

    # Number of columns to update: n_cols = n - k - 1
    movq    %rbp, %rax
    subq    %rbx, %rax
    decq    %rax                    # rax = n - k - 1
    testq   %rax, %rax
    jle     .Lupdate_done           # no columns to update
    shlq    $3, %rax                # rax = bytes per row to update

.Lupdate_outer_loop:
    cmpq    %r11, %rbp
    jge     .Lupdate_done

    # factor = A[i][k]
    movsd   (%r10, %rbx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0       # broadcast factor to ymm0

    # row_i update pointer (columns k+1 .. n-1)
    leaq    8(%r10, %rbx, 8), %r9

    xorq    %rcx, %rcx              # byte offset

.Lupdate_inner_vec_loop:
    cmpq    %rax, %rcx
    jge     .Lupdate_inner_scalar
    leaq    32(%rcx), %rdx
    cmpq    %rdx, %rax
    jl      .Lupdate_inner_scalar   # less than 32 bytes left

    vmovupd (%r9, %rcx), %ymm1      # row_i segment
    vmovupd (%r8, %rcx), %ymm2      # row_k segment
    vmulpd  %ymm0, %ymm2, %ymm2     # ymm2 = factor * row_k
    vsubpd  %ymm2, %ymm1, %ymm1     # ymm1 = row_i - factor*row_k
    vmovupd %ymm1, (%r9, %rcx)
    addq    $32, %rcx
    jmp     .Lupdate_inner_vec_loop

.Lupdate_inner_scalar:
    cmpq    %rax, %rcx
    jge     .Lupdate_inner_done
    movsd   (%r9, %rcx), %xmm1
    movsd   (%r8, %rcx), %xmm2
    mulsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%r9, %rcx)
    addq    $8, %rcx
    jmp     .Lupdate_inner_scalar

.Lupdate_inner_done:
    # Next row i
    addq    %r15, %r10
    incq    %r11
    jmp     .Lupdate_outer_loop

.Lupdate_done:
    # ---------------------------------------------------------
    # End of outer loop iteration
    # ---------------------------------------------------------
    addq    %r15, %r14          # row_k_ptr += stride
    incq    %rbx                # k++
    jmp     .Louter_loop

.Lzero_pivot_column:
    # Record first zero pivot column if not already recorded
    cmpq    $-1, (%rsp)
    jne     .Lskip_column
    movq    %rbx, (%rsp)        # first_zero_pivot = k
.Lskip_column:
    # Skip swap, divide, update; just advance to next column
    addq    %r15, %r14
    incq    %rbx
    jmp     .Louter_loop

.Ldone:
    # Return first_zero_pivot+1 if any, else 0
    movq    (%rsp), %rax
    cmpq    $-1, %rax
    jne     .Lreturn_nonzero
    xorq    %rax, %rax
    jmp     .Lreturn

.Lreturn_nonzero:
    incq    %rax                # return k+1

.Lreturn:
    addq    $8, %rsp            # deallocate first_zero_pivot slot
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size lu, .-lu
