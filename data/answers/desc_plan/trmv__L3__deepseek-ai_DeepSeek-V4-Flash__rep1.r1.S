    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Inputs:
    #   rdi = n
    #   rsi = L
    #   rdx = x
    #   rcx = y

    test %rdi, %rdi
    jle .L_done              # if n <= 0, return (though n >= 1 guaranteed)

    xor %r8, %r8             # r8 = row index i = 0

.L_row_loop:
    # r8 = i, compute row base = L + i*n*8
    mov %r8, %rax
    imul %rdi, %rax          # rax = i*n
    lea (%rsi,%rax,8), %r10  # r10 = L_row = L + i*n*8

    # For this row, we need sum_{j=0..i} L[i*n+j] * x[j]
    # We'll accumulate in xmm0 (scalar for simplicity to avoid mixing issues)
    vxorpd %xmm0, %xmm0, %xmm0  # accumulator = 0
    
    xor %r11, %r11           # r11 = j = 0
    mov %r8, %r9             # r9 = i (loop bound)

    # Process 4 elements at a time with AVX
    cmp $3, %r9
    jl .L_avx_skip           # if i < 3, skip AVX

.L_avx_loop:
    # Check if j+3 <= i
    mov %r9, %rax
    sub $3, %rax
    cmp %rax, %r11
    jg .L_avx_done

    # Load 4 L elements and 4 x elements
    vmovupd (%r10,%r11,8), %ymm1
    vmovupd (%rdx,%r11,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    # Add all 4 elements of ymm3 to xmm0
    vhaddpd %ymm3, %ymm3, %ymm3    # horizontal add pairs (lower: a0+a1, a2+a3)
    vperm2f128 $0x01, %ymm3, %ymm3, %ymm4  # move upper 128 to lower
    vaddpd %xmm3, %xmm4, %xmm5      # add the two halves
    vaddsd %xmm5, %xmm0, %xmm0      # add to accumulator
    add $4, %r11
    jmp .L_avx_loop

.L_avx_done:
.L_avx_skip:
    # Process 2 elements at a time with SSE (if remainder >= 2)
    mov %r9, %rax
    sub %r11, %rax
    inc %rax                    # remaining = i - j + 1
    cmp $2, %rax
    jl .L_sse_skip

.L_sse_loop:
    # Check if j+1 <= i
    mov %r9, %rax
    sub $1, %rax
    cmp %rax, %r11
    jg .L_sse_done

    movupd (%r10,%r11,8), %xmm1
    movupd (%rdx,%r11,8), %xmm2
    vmulpd %xmm1, %xmm2, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3    # pair sum
    vaddsd %xmm3, %xmm0, %xmm0
    add $2, %r11
    jmp .L_sse_loop

.L_sse_done:
.L_sse_skip:
    # Scalar remainder (0 or 1 element)
    cmp %r9, %r11
    jg .L_store_result

    movsd (%r10,%r11,8), %xmm1
    movsd (%rdx,%r11,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

.L_store_result:
    movsd %xmm0, (%rcx,%r8,8)
    inc %r8
    cmp %rdi, %r8
    jl .L_row_loop

.L_done:
    ret
    .size trmv, .-trmv
