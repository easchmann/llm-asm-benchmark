.section .text
.globl mvt
.type mvt, @function

mvt:
    # Arguments (System V AMD64):
    #   rdi = n
    #   rsi = x1
    #   rdx = x2
    #   rcx = y_1
    #   r8  = y_2
    #   r9  = A

    # ----------------------------------------------------------------
    # Loop 1: x1[i] += A[i*n + j] * y_1[j]
    # ----------------------------------------------------------------
    xor     %eax, %eax              # i = 0

.Lloop1_i:
    cmp     %rdi, %rax
    jge     .Lloop1_done

    mov     %rax, %r10
    imul    %rdi, %r10              # r10 = i * n
    lea     (%r9, %r10, 8), %r11    # r11 = &A[i*n]  (base of row i)

    movsd   (%rsi, %rax, 8), %xmm0  # xmm0 = x1[i] (running sum)

    xor     %r12d, %r12d            # j = 0

.Lloop1_j:
    cmp     %rdi, %r12
    jge     .Lloop1_j_done

    movsd   (%r11, %r12, 8), %xmm1  # A[i*n + j]
    mulsd   (%rcx, %r12, 8), %xmm1  # * y_1[j]
    addsd   %xmm1, %xmm0
    inc     %r12
    jmp     .Lloop1_j

.Lloop1_j_done:
    movsd   %xmm0, (%rsi, %rax, 8)
    inc     %rax
    jmp     .Lloop1_i

.Lloop1_done:

    # ----------------------------------------------------------------
    # Loop 2: x2[i] += A[j*n + i] * y_2[j]
    # ----------------------------------------------------------------
    xor     %eax, %eax              # i = 0

.Lloop2_i:
    cmp     %rdi, %rax
    jge     .Ldone

    movsd   (%rdx, %rax, 8), %xmm0  # xmm0 = x2[i] (running sum)

    xor     %r12d, %r12d            # j = 0

.Lloop2_j:
    cmp     %rdi, %r12
    jge     .Lloop2_j_done

    mov     %r12, %r10
    imul    %rdi, %r10              # r10 = j * n
    add     %rax, %r10              # r10 = j * n + i

    movsd   (%r9, %r10, 8), %xmm1   # A[j*n + i]
    mulsd   (%r8, %r12, 8), %xmm1   # * y_2[j]
    addsd   %xmm1, %xmm0
    inc     %r12
    jmp     .Lloop2_j

.Lloop2_j_done:
    movsd   %xmm0, (%rdx, %rax, 8)
    inc     %rax
    jmp     .Lloop2_i

.Ldone:
    ret
.size mvt, .-mvt
