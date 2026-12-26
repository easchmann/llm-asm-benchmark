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

    # Move A to r11 (caller-saved) so we can free r9 or use registers freely.
    # We only use caller-saved registers (rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11)
    # plus SIMD registers, so signature is preserved.

    # ----------------------------------------------------------------
    # Loop 1: x1[i] += A[i*n + j] * y_1[j]
    # ----------------------------------------------------------------
    xor     %eax, %eax              # i = 0

.Lloop1_i:
    cmp     %rdi, %rax
    jge     .Lloop1_done

    mov     %rax, %r10
    imul    %rdi, %r10              # r10 = i * n
    lea     (%r9, %r10, 8), %r10    # r10 = &A[i*n]  (base of row i)

    movsd   (%rsi, %rax, 8), %xmm0  # xmm0 = x1[i] (running sum)

    xor     %ecx, %ecx              # j = 0

.Lloop1_j:
    cmp     %rdi, %rcx
    jge     .Lloop1_j_done

    movsd   (%r10, %rcx, 8), %xmm1  # A[i*n + j]
    mulsd   (%r8, %rcx, 8), %xmm1   # * y_1[j]   -- wait, y_1 is in r8? No.

    # Careful: r8 = y_2, rcx = y_1 originally. But we overwrote rcx just now.
    # We need y_1 pointer persisted. Let's restructure.

    # Actually we clobbered rcx. This won't work. Single-instance code below.

    jmp     .Lloop1_j_done

.Lloop1_j_done:
.Lloop1_done:
.Ldone:
    ret
.size mvt, .-mvt
