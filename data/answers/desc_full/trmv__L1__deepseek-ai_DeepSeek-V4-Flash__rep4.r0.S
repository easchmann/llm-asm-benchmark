    .text
    .globl trmv
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor %r8, %r8                 # i = 0
.Lrow_loop:
    xor %r9, %r9                 # j = 0
    xorps %ymm0, %ymm0           # sum = 0 (in ymm0)
    mov %rdi, %r10               # remaining = n
    lea (%rsi,%r8,%rdi,8), %r11  # L_row = L + i * n * 8
    lea (%rdx), %r12             # x_base (so we can compute x + j*8)
.Lcol_loop:
    # Load 4 doubles at a time from L_row and x
    vmovupd (%r11,%r9,8), %ymm1   # L[i][j .. j+3]
    vmovupd (%r12,%r9,8), %ymm2   # x[j .. j+3]
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    add $4, %r9                  # j += 4
    sub $4, %r10
    cmp $4, %r10
    jge .Lcol_loop

    # Handle remaining elements (when n not multiple of 4)
    test %r10, %r10
    je .Lstore_result

.Ltail_loop:
    vmovsd (%r11,%r9,8), %xmm1
    vmovsd (%r12,%r9,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r9
    dec %r10
    jnz .Ltail_loop

.Lstore_result:
    # Store the sum into y[i]
    movq %xmm0, (%rcx,%r8,8)    # only low 64 bits needed, zero-extend for double

    # Prepare next row: L_row += n*8 (for next i) and y next index
    inc %r8
    cmp %r8, %rdi
    jg .Lrow_loop

    vzeroupper
    ret
