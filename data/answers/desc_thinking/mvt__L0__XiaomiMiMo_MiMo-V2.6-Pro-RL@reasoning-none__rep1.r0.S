.globl mvt
.text

mvt:
    # Argument registers:
    #   rdi = n
    #   rsi = x1
    #   rdx = x2
    #   rcx = y_1
    #   r8  = y_2
    #   r9  = A

    # ------------------------------------------------------------------
    # Loop 1: x1[i] += A[i*n + j] * y_1[j]
    # ------------------------------------------------------------------
    mov     rdi, r10            # copy n to loop counter i
    xor     eax, eax            # i = 0

.loop1_i:
    cmp     rax, r10
    jge     .loop1_done

    mov     r11, rax
    imul    r11, rdi            # r11 = i * n
    lea     r12, [r9 + r11*8]   # r12 = &A[i*n]

    movsd   xmm0, [rsi + rax*8] # xmm0 = x1[i]

    xor     ecx, ecx            # j = 0

.loop1_j:
    cmp     rcx, rdi
    jge     .loop1_j_done

    movsd   xmm1, [r12 + rcx*8] # A[i*n + j]
    mulsd   xmm1, [r8 + rcx*8]  # * y_1[j]
    addsd   xmm0, xmm1
    inc     rcx
    jmp     .loop1_j

.loop1_j_done:
    movsd   [rsi + rax*8], xmm0
    inc     rax
    jmp     .loop1_i

.loop1_done:

    # ------------------------------------------------------------------
    # Loop 2: x2[i] += A[j*n + i] * y_2[j]
    # ------------------------------------------------------------------
    mov     rdi, r10            # copy n to loop counter i
    xor     eax, eax            # i = 0

.loop2_i:
    cmp     rax, r10
    jge     .done

    movsd   xmm0, [rdx + rax*8] # xmm0 = x2[i]

    xor     ecx, ecx            # j = 0

.loop2_j:
    cmp     rcx, rdi
    jge     .loop2_j_done

    mov     r11, rcx
    imul    r11, rdi            # r11 = j * n
    add     r11, rax            # r11 = j * n + i

    movsd   xmm1, [r9 + r11*8]  # A[j*n + i]
    mulsd   xmm1, [r12 + rcx*8] # * y_2[j]  (r12 reused as y_2 base)
    addsd   xmm0, xmm1
    inc     rcx
    jmp     .loop2_j

.loop2_j_done:
    movsd   [rdx + rax*8], xmm0
    inc     rax
    jmp     .loop2_i

.done:
    ret
