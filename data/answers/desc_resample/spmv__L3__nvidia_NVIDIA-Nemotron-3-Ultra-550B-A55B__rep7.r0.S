.section .text
.global spmv
.type spmv, @function
spmv:
    # Prologue: save callee-saved registers we use
    pushq   %r12
    pushq   %rbp
    movq    %rsp, %rbp

    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # [rbp+16] = y   (since rbp points to saved rbp, return address at rbp+8, 7th arg at rbp+16)

    # Move arguments to convenient registers
    movq    %rdi, %r11        # r11 = nrows (loop count)
    movq    %rdx, %r12        # r12 = rowptr (callee-saved)
    movq    16(%rbp), %r10    # r10 = y
    # rcx = col, r8 = val, r9 = x already in place

    # Initialize row index i = 0
    xorq    %rax, %rax        # rax = i (row index)

.loop_rows:
    cmpq    %r11, %rax
    jge     .done_rows

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r12, %rax, 8), %rdx       # rdx = start = rowptr[i]
    movq    8(%r12, %rax, 8), %rsi      # rsi = end = rowptr[i+1]

    # Initialize sum = 0.0 in xmm0
    xorpd   %xmm0, %xmm0

    # Inner loop over nonzeros in row i
    cmpq    %rsi, %rdx
    jge     .store_result

    # Unroll inner loop by 2 for better ILP
.inner_loop:
    # First element
    movq    (%rcx, %rdx, 8), %rdi       # rdi = col[index]
    movsd   (%r8, %rdx, 8), %xmm1       # xmm1 = val[index]
    movsd   (%r9, %rdi, 8), %xmm2       # xmm2 = x[col]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx

    cmpq    %rsi, %rdx
    jge     .store_result

    # Second element
    movq    (%rcx, %rdx, 8), %rdi
    movsd   (%r8, %rdx, 8), %xmm1
    movsd   (%r9, %rdi, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx

    cmpq    %rsi, %rdx
    jl      .inner_loop

.store_result:
    movsd   %xmm0, (%r10, %rax, 8)      # y[i] = sum

    incq    %rax                        # i++
    jmp     .loop_rows

.done_rows:
    # Epilogue
    popq    %rbp
    popq    %r12
    ret

.size spmv, .-spmv
