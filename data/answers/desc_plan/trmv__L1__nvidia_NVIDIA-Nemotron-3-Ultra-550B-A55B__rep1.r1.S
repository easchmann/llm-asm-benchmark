.text
.globl trmv
.type trmv, @function

trmv:
    /* ------------------------------------------------------------
     * Register setup (System V AMD64 ABI)
     * On entry:
     *   RDI = n
     *   RSI = L (matrix base)
     *   RDX = x (input vector)
     *   RCX = y (output vector)
     * ------------------------------------------------------------ */
    mov     %rsi, %r9          # R9 = row_ptr = L
    mov     %rdx, %r11         # R11 = x_base = x
    mov     %rcx, %r10         # R10 = y_ptr  = y
    mov     %rdi, %rsi         # RSI = n (loop bound)
    imul    $8, %rdi           # RDI = stride = n * 8 (bytes)
    xor     %r8, %r8           # R8  = i = 0

outer_loop:
    cmp     %r8, %rsi
    jge     done               # if i >= n, exit

    /* Clear scalar accumulator */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* Inner loop: j = 0 .. i */
    xor     %rax, %rax         # RAX = j = 0

inner_loop:
    vmovsd  (%r9,%rax,8), %xmm1     # load L[i][j]
    vmovsd  (%r11,%rax,8), %xmm2    # load x[j]
    vmulsd  %xmm2, %xmm1, %xmm1     # multiply
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate
    inc     %rax                    # j++
    cmp     %r8, %rax
    jle     inner_loop              # while j <= i

    /* Store result */
    vmovsd  %xmm0, (%r10)

    /* Advance to next row */
    add     %rdi, %r9                # row_ptr += stride
    add     $8, %r10                 # y_ptr   += 8
    inc     %r8                      # i++
    jmp     outer_loop

done:
    vzeroupper
    ret

.size trmv, .-trmv
