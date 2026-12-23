.text
.globl spmv
.type spmv, @function
spmv:
    /* Prologue: load 7th argument (y) from stack and save callee-saved RBX */
    movq    8(%rsp), %r10       # y = 7th argument
    pushq   %rbx                # save RBX

    /* Register setup */
    movq    %rdi, %rbx          # RBX = nrows (outer loop counter)
    movq    %rcx, %r11          # R11 = col (base pointer)
    movq    %rdx, %rsi          # RSI = rowptr (points to rowptr[i])
    leaq    8(%rdx), %rdi       # RDI = rowptr+8 (points to rowptr[i+1])
    # R8  = val (base pointer, unchanged)
    # R9  = x   (base pointer, unchanged)
    # R10 = y   (base pointer, loaded above)

.row_loop:
    /* Initialize accumulator to 0.0 for every row (including empty rows) */
    xorpd   %xmm0, %xmm0        # XMM0 = 0.0 (s)

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rsi), %rax        # RAX = rowptr[i] (start index k)
    movq    (%rdi), %rcx        # RCX = rowptr[i+1] (end index)
    subq    %rax, %rcx          # RCX = count = end - start
    jle     .inner_done         # Skip inner loop if row is empty (count <= 0)

.inner_loop:
    /* k in RAX, count in RCX */
    movq    (%r11,%rax,8), %rdx     # RDX = col[k]
    movsd   (%r8,%rax,8), %xmm1     # XMM1 = val[k]
    mulsd   (%r9,%rdx,8), %xmm1     # XMM1 *= x[col[k]]
    addsd   %xmm1, %xmm0            # s += val[k] * x[col[k]]
    incq    %rax                    # k++
    decq    %rcx                    # count--
    jnz     .inner_loop             # Loop until count == 0

.inner_done:
    movsd   %xmm0, (%r10)           # y[i] = s
    addq    $8, %r10                # Advance y pointer
    addq    $8, %rsi                # Advance rowptr[i] pointer
    addq    $8, %rdi                # Advance rowptr[i+1] pointer
    decq    %rbx                    # Decrement row counter
    jnz     .row_loop               # Loop until all rows processed

    /* Epilogue */
    popq    %rbx
    ret

.size spmv, .-spmv
