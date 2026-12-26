.text
.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    mov     %rdi, %rax            # rax = n
    and     $-4, %rax             # rax = n & -4 (vector loop limit)
    xor     %r10, %r10            # r10 = i = 0

.Louter_loop:
    cmp     %rdi, %r10            # i < n ?
    jge     .Lexit

    vxorpd  %ymm2, %ymm2, %ymm2   # acc_A = 0
    vxorpd  %ymm3, %ymm3, %ymm3   # acc_B = 0
    xor     %r11, %r11            # r11 = j = 0

.Lvector_loop:
    cmp     %rax, %r11            # j < n_aligned ?
    jge     .Lreduce

    vmovupd (%r8, %r11, 8), %ymm4     # load x[j..j+3]
    vmovupd (%rsi, %r11, 8), %ymm5    # load A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5       # A * x
    vaddpd  %ymm5, %ymm2, %ymm2       # acc_A +=

    vmovupd (%rdx, %r11, 8), %ymm5    # load B[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5       # B * x
    vaddpd  %ymm5, %ymm3, %ymm3       # acc_B +=

    add     $4, %r11
    jmp     .Lvector_loop

.Lreduce:
    # Horizontal sum of ymm2 -> xmm2 (low 64 bits)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Horizontal sum of ymm3 -> xmm3 (low 64 bits)
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

.Lscalar_loop:
    cmp     %rdi, %r11            # j < n ?
    jge     .Lstore_results

    movsd   (%r8, %r11, 8), %xmm4      # x[j]
    movsd   (%rsi, %r11, 8), %xmm5     # A[i][j]
    mulsd   %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2        # acc_A +=

    movsd   (%rdx, %r11, 8), %xmm5     # B[i][j]
    mulsd   %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3        # acc_B +=

    inc     %r11
    jmp     .Lscalar_loop

.Lstore_results:
    movsd   %xmm2, (%rcx, %r10, 8)     # tmp[i] = acc_A

    vmulsd  %xmm0, %xmm2, %xmm4        # alpha * acc_A
    vmulsd  %xmm1, %xmm3, %xmm5        # beta * acc_B
    vaddsd  %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%r9, %r10, 8)      # y[i] = alpha*tmp[i] + beta*acc_B

    # Advance row pointers by n * 8 bytes
    lea     (%rsi, %rdi, 8), %rsi
    lea     (%rdx, %rdi, 8), %rdx

    inc     %r10
    jmp     .Louter_loop

.Lexit:
    vzeroupper
    ret
.size gesummv, .-gesummv
