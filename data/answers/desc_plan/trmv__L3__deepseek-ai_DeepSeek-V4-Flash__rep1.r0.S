    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Inputs:
    #   rdi = n
    #   rsi = L
    #   rdx = x
    #   rcx = y

    # Special case n == 1
    cmp $1, %rdi
    jne .L_general
    movsd (%rsi), %xmm0
    mulsd (%rdx), %xmm0
    movsd %xmm0, (%rcx)
    ret

.L_general:
    # Preserve n in r8 (we'll use r8 as row counter, but save n first)
    mov %rdi, %r8           # r8 = row index i (starts at 0)
    xor %r9, %r9            # r9 = column index j (not used as persistent)

    # Outer loop over rows
.L_row_loop:
    # r8 = i, need to compute row base = L + i*n*8
    mov %r8, %rax           # rax = i
    imul %rdi, %rax         # rax = i*n
    lea (%rsi,%rax,8), %r10 # r10 = L + i*n*8 (row base)

    # Zero accumulator for this row
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = 0 (AVX accumulator)

    # Inner loop over columns j = 0..i
    xor %r11, %r11          # r11 = j = 0
    mov %r8, %r9            # r9 = i (loop bound)

    # Check if we can do AVX chunks (need at least 4 columns: i >= 3)
    cmp $3, %r9
    jl .L_check_sse

    # AVX loop: while j+3 <= i
.L_avx_loop:
    cmp $3, %r11            # if j+3 > i, exit
    jg .L_avx_done
    # Actually need: if (j+3 > i) break; so compare j with i-3
    mov %r9, %rax
    sub $3, %rax
    cmp %rax, %r11
    jg .L_avx_done

    # Load 4 L elements: L_row + j*8
    vmovupd (%r10,%r11,8), %ymm1
    # Load 4 x elements: x + j*8
    vmovupd (%rdx,%r11,8), %ymm2
    # FMA: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    add $4, %r11
    jmp .L_avx_loop

.L_avx_done:
    # Check for SSE tail (need 2 more columns)
.L_check_sse:
    # Compute remaining = i - j + 1
    mov %r9, %rax
    sub %r11, %rax
    inc %rax                # rax = remaining count
    cmp $2, %rax
    jl .L_scalar_tail

    # SSE loop: while j+1 <= i
.L_sse_loop:
    mov %r9, %rax
    sub $1, %rax
    cmp %rax, %r11
    jg .L_sse_done

    # Load 2 L elements
    movupd (%r10,%r11,8), %xmm1
    # Load 2 x elements
    movupd (%rdx,%r11,8), %xmm2
    # FMA: xmm0 += xmm1 * xmm2 (only lower 128 bits of ymm0)
    vfmadd231pd %xmm1, %xmm2, %xmm0
    add $2, %r11
    jmp .L_sse_loop

.L_sse_done:
    # Scalar tail (exactly one element)
.L_scalar_tail:
    cmp %r9, %r11
    jg .L_store_result

    # Load single L element and x element
    movsd (%r10,%r11,8), %xmm1
    movsd (%rdx,%r11,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    add $1, %r11

.L_store_result:
    # Store y[i] = sum in ymm0 (store lower double)
    vmovsd %xmm0, (%rcx,%r8,8)
    
    # Increment i
    inc %r8
    cmp %rdi, %r8
    jl .L_row_loop

    # Done
    ret
    .size trmv, .-trmv
