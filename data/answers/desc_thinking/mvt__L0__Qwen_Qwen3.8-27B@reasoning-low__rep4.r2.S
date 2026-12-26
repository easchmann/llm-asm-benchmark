.globl mvt
.text

mvt:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbp      # n
    mov %rsi, %rbx      # x1
    mov %rdx, %r12      # x2
    mov %rcx, %r13      # y_1
    mov %r8, %r14       # y_2
    mov %r9, %r15       # A

    # n_aligned = n & ~7
    mov %rbp, %r11
    andq $-8, %r11

    # ========== PART 1: x1[i] += dot(A_row_i, y_1) ==========
    xorl %ecx, %ecx
.Lp1_outer:
    cmp %rbp, %rcx
    jge .Lp1_done

    # row_start = A + i * n * 8
    mov %rcx, %rax
    mul %rbp
    lea (%r15, %rax, 8), %rax

    mov %rax, %r8           # row_ptr
    mov %r13, %r9           # y1_ptr
    mov %r11, %r10          # n_aligned

    vxorpd %ymm0, %ymm0, %ymm0

    shrq $3, %r10           # iterations = n_aligned / 8
.Lp1_vec:
    vmovupd (%r9), %ymm2
    vmulpd (%r8), %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $64, %r8
    addq $64, %r9
    decq %r10
    jnz .Lp1_vec

    # Tail: (n & 7) scalar elements accumulated in xmm3
    mov %rbp, %r10
    andq $7, %r10
    vxorpd %xmm3, %xmm3, %xmm3
.Lp1_tail:
    movsd (%r8), %xmm1
    movsd (%r9), %xmm2
    vmulpd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    addq $8, %r8
    addq $8, %r9
    decq %r10
    jnz .Lp1_tail

    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $0xB1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $0xAA, %xmm0, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0

    # Add tail scalar
    vaddsd %xmm3, %xmm0, %xmm0

    # x1[i] += sum
    lea (%rbx, %rcx, 8), %rax
    vaddsd (%rax), %xmm0, %xmm0
    movsd %xmm0, (%rax)

    incq %rcx
    jmp .Lp1_outer
.Lp1_done:

    # ========== PART 2: x2[i] += sum_j A[j*n+i] * y_2[j] ==========
    # Loop order swapped: for j, for i: x2[i] += A[j*n+i] * y_2[j]
    # This allows contiguous access to both A row and x2.
    xorl %ecx, %ecx
.Lp2_outer:
    cmp %rbp, %rcx
    jge .Lp2_done

    # val = y_2[j], broadcast to ymm1
    movsd (%r14, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm1

    # row_ptr = A + j * n * 8
    mov %rcx, %rax
    mul %rbp
    lea (%r15, %rax, 8), %r8

    # x2_ptr = x2
    mov %r12, %r9
    mov %r11, %r10          # n_aligned

    shrq $3, %r10
.Lp2_vec:
    vmulpd (%r8), %ymm1, %ymm2
    vaddpd (%r9), %ymm2, %ymm3
    vmovupd %ymm3, (%r9)
    addq $64, %r8
    addq $64, %r9
    decq %r10
    jnz .Lp2_vec

    # Tail: (n & 7) scalar elements
    mov %rbp, %r10
    andq $7, %r10
    jz .Lp2_tail_done
.Lp2_tail:
    movsd (%r8), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vaddsd (%r9), %xmm1, %xmm1
    movsd %xmm1, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %r10
    jnz .Lp2_tail
.Lp2_tail_done:

    incq %rcx
    jmp .Lp2_outer
.Lp2_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
