.text
.globl spmv
.type spmv, @function

# spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
# System V x86-64 calling convention:
#   %rdi = nrows
#   %rsi = ncols
#   %rdx = rowptr
#   %rcx = col
#   %r8  = val
#   %r9  = x
#   %rsp+8 = y (7th arg, on stack)

# We need to compute y[i] = sum_{j=rowptr[i]}^{rowptr[i+1]-1} val[j] * x[col[j]]

# Strategy:
# For each row i from 0 to nrows-1:
#   acc = 0
#   for j from rowptr[i] to rowptr[i+1]-1:
#     acc += val[j] * x[col[j]]
#   y[i] = acc

# We'll use scalar operations with SSE2 for double-precision FMA-like ops (multiply + add).

spmv:
    # Save callee-saved registers we might use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # %rdi = nrows
    # %rsi = ncols (we won't actually need this directly, but it's there)
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # y pointer is at 8(%rsp) after the pushes? Let's be careful.

    # After pushing 8 registers, %rsp has moved down by 8*8=64 bytes.
    # The 7th argument (y) is at the original %rsp+8. Now original %rsp is at %rsp+64.
    # So y is at 64+8 = 72(%rsp)? Let me recalculate.
    
    # Original stack pointer when function entered: let's call it RSP0.
    # y is at RSP0+8.
    # We pushed 8 registers, so current RSP = RSP0 - 64.
    # Therefore, y is at current RSP + 64 + 8 = current RSP + 72.
    
    movq    72(%rsp), %r15      # %r15 = y pointer

    # %r12 = rowptr
    movq    %rdx, %r12
    # %r13 = col
    movq    %rcx, %r13
    # %r14 = val
    movq    %r8, %r14
    # %r10 = x
    movq    %r9, %r10
    # %rbx = nrows
    movq    %rdi, %rbx

    # We'll loop over rows.
    # For each row i:
    #   start = rowptr[i]
    #   end = rowptr[i+1]
    #   y[i] = 0
    #   for j = start to end-1:
    #     y[i] += val[j] * x[col[j]]

    # Use %r11 as loop index for rows (i)
    xorq    %r11, %r11

row_loop:
    # Check if i < nrows
    cmpq    %rbx, %r11
    jge     done

    # Compute rowptr[i] and rowptr[i+1]
    # %rdi was nrows, we saved it in %rbx. Let's use a temp.
    # rowptr[i] = *(rowptr + i)
    movq    (%r12, %r11, 8), %rax    # start index
    leaq    1(%r11), %rcx           # i+1
    movq    (%r12, %rcx, 8), %rdx   # end index

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0

    # If start == end, skip inner loop
    cmpq    %rdx, %rax
    je      store_row

inner_loop:
    # j = %rax
    # col[j] = *(col + j*8)
    movq    (%r13, %rax, 8), %rsi    # column index
    
    # x[col[j]] = *(x + col*8)
    movsd   (%r10, %rsi, 8), %xmm1   # x[col]
    
    # val[j] = *(val + j*8)
    movsd   (%r14, %rax, 8), %xmm2   # val[j]
    
    # acc += val[j] * x[col]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    # j++
    incq    %rax
    cmpq    %rdx, %rax
    jl      inner_loop

store_row:
    # Store y[i] = acc
    movq    (%r15, %r11, 8), %xmm1  # load existing y[i] (undefined, but we overwrite)
    # Actually, we can just store directly
    movsd   %xmm0, (%r15, %r11, 8)

    # i++
    incq    %r11
    jmp     row_loop

done:
    # Restore registers
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
