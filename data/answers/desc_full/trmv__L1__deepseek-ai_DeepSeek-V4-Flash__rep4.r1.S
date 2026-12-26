    .text
    .globl trmv
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor %r8, %r8                 # i = 0
.Lrow_loop:
    xor %r9, %r9                 # j = 0
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0 (in ymm0)
    mov %rdi, %r10               # remaining = n
    # Fix: compute row pointer properly with a separate multiplication
    mov %rdi, %rax               # rax = n
    imul %r8, %rax               # rax = i * n
    shl $3, %rax                 # rax = i * n * 8
    lea (%rsi,%rax), %r11        # L_row = L + i * n * 8
    
    # x_base is just rdx
    mov %rdx, %r12               # x_base
    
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
    vmovsd %xmm0, (%rcx,%r8,8)    # store low 64 bits

    # Prepare next row: L_row += n*8 (for next i) and y next index
    inc %r8
    cmp %r8, %rdi
    jg .Lrow_loop

    vzeroupper
    ret
