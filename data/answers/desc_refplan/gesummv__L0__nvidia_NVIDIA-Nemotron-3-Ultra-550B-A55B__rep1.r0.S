.text
.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    mov     rax, rdi            # rax = n
    and     rax, -4             # rax = n & -4 (vector loop limit)
    xor     r10, r10            # r10 = i = 0

.Louter_loop:
    cmp     r10, rdi            # i < n ?
    jge     .Lexit

    vxorpd  ymm2, ymm2, ymm2    # acc_A = 0
    vxorpd  ymm3, ymm3, ymm3    # acc_B = 0
    xor     r11, r11            # r11 = j = 0

.Lvector_loop:
    cmp     r11, rax            # j < n_aligned ?
    jge     .Lreduce

    vmovupd ymm4, [r8 + r11*8]  # load x[j..j+3]
    vmovupd ymm5, [rsi + r11*8] # load A[i][j..j+3]
    vmulpd  ymm5, ymm5, ymm4    # A * x
    vaddpd  ymm2, ymm2, ymm5    # acc_A +=

    vmovupd ymm5, [rdx + r11*8] # load B[i][j..j+3]
    vmulpd  ymm5, ymm5, ymm4    # B * x
    vaddpd  ymm3, ymm3, ymm5    # acc_B +=

    add     r11, 4
    jmp     .Lvector_loop

.Lreduce:
    # Horizontal sum of ymm2 -> xmm2 (low 64 bits)
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4
    vhaddpd xmm2, xmm2, xmm2

    # Horizontal sum of ymm3 -> xmm3 (low 64 bits)
    vextractf128 xmm4, ymm3, 1
    vaddpd  xmm3, xmm3, xmm4
    vhaddpd xmm3, xmm3, xmm3

.Lscalar_loop:
    cmp     r11, rdi            # j < n ?
    jge     .Lstore_results

    movsd   xmm4, [r8 + r11*8]      # x[j]
    movsd   xmm5, [rsi + r11*8]     # A[i][j]
    mulsd   xmm5, xmm4
    vaddsd  xmm2, xmm2, xmm5        # acc_A +=

    movsd   xmm5, [rdx + r11*8]     # B[i][j]
    mulsd   xmm5, xmm4
    vaddsd  xmm3, xmm3, xmm5        # acc_B +=

    inc     r11
    jmp     .Lscalar_loop

.Lstore_results:
    movsd   [rcx + r10*8], xmm2     # tmp[i] = acc_A

    vmulsd  xmm4, xmm0, xmm2        # alpha * acc_A
    vmulsd  xmm5, xmm1, xmm3        # beta * acc_B
    vaddsd  xmm4, xmm4, xmm5
    movsd   [r9 + r10*8], xmm4      # y[i] = alpha*tmp[i] + beta*acc_B

    # Advance row pointers by n * 8 bytes
    lea     rsi, [rsi + rdi*8]
    lea     rdx, [rdx + rdi*8]

    inc     r10
    jmp     .Louter_loop

.Lexit:
    vzeroupper
    ret
.size gesummv, .-gesummv
