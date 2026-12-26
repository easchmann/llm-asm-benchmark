.globl syrk
.text

syrk:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15          # n
    mov %rsi, %r14          # m
    mov %rdx, %r13          # C
    mov %rcx, %r12          # A
    movsd %xmm0, %xmm12     # alpha (use movsd for scalar)
    movsd %xmm1, %xmm13     # beta

    xor %rbx, %rbx          # i = 0
.L_i_loop:
    cmp %r15, %rbx
    jge .L_end_i

    # scale row i by beta (C[i*n + j] *= beta, j = 0..i)
    imul %rbx, %r15, %rax   # i*n
    lea (%r13,%rax,8), %r10 # base_C = C + i*n*8
    xor %r9, %r9            # j = 0
.L_scale_j:
    cmp %rbx, %r9
    jg .L_scale_done
    movsd (%r10,%r9,8), %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, (%r10,%r9,8)
    inc %r9
    jmp .L_scale_j
.L_scale_done:

    # main k loop (k = 0 .. m-1)
    xor %rbp, %rbp          # k = 0
.L_k_loop:
    cmp %r14, %rbp
    jge .L_k_done

    # compute factor = alpha * A[i*m + k]
    imul %rbx, %r14, %rax   # i*m
    add %rbp, %rax          # i*m + k
    movsd (%r12,%rax,8), %xmm0
    movsd %xmm12, %xmm1     # alpha
    mulsd %xmm1, %xmm0      # alpha * A[i][k]

    # broadcast factor to ymm8
    vbroadcastsd %xmm0, %ymm8

    # base pointer for column k in A: A + k*8
    lea (%r12,%rbp,8), %r11

    # inner j loop
    xor %r9, %r9            # j = 0

    # AVX2: process 8 doubles at a time
.L_vec8:
    lea 8(%r9), %rdx
    cmp %rbx, %rdx
    jg .L_vec2

    vmovupd (%r10,%r9,8), %ymm0       # load C[i*n + j .. j+7]
    imul %r9, %r14, %rax
    lea (%r11,%rax,8), %rcx           # address of A[j*m + k]
    vmovupd (%rcx), %ymm1             # load A[j*m + k .. j*m + k + 7]
    vmulpd %ymm8, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%r9,8)

    add $8, %r9
    jmp .L_vec8

.L_vec2:
    # SSE2: process 2 doubles at a time
    lea 2(%r9), %rdx
    cmp %rbx, %rdx
    jg .L_scalar

    movupd (%r10,%r9,8), %xmm0
    imul %r9, %r14, %rax
    lea (%r11,%rax,8), %rcx
    movupd (%rcx), %xmm1
    # broadcast factor (low 64 bits of ymm8) to xmm2
    vmovddup %xmm8, %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    movupd %xmm0, (%r10,%r9,8)

    add $2, %r9
    jmp .L_vec2

.L_scalar:
    cmp %rbx, %r9
    jg .L_j_done

    movsd (%r10,%r9,8), %xmm0
    imul %r9, %r14, %rax
    lea (%r11,%rax,8), %rcx
    movsd (%rcx), %xmm1
    vmovddup %xmm8, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%r9,8)

    inc %r9
    jmp .L_scalar

.L_j_done:
    inc %rbp
    jmp .L_k_loop
.L_k_done:

    inc %rbx
    jmp .L_i_loop
.L_end_i:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
