    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Save 7th argument (r) from stack before modifying rsp
    mov     8(%rsp), %r11

    # Save callee-saved registers
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10
    push    %r11
    push    %rbx
    mov     %rsp, %rbp

    # Map arguments to callee-saved registers
    mov     %rdi, %r12           # m
    mov     %rsi, %r13           # n
    mov     %rdx, %r14           # A
    mov     %rcx, %r15           # s
    mov     %r8,  %r10           # q
    mov     %r9,  %rbx           # p
    # %r11 = r (loaded from stack above)

    # --- Zero s[0..m-1] ---
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %r15, %rax
    mov     %r12, %rcx
    shr     $2, %rcx
    jz      .Lz_tail
.Lz_main:
    vmovupd %ymm0, (%rax)
    add     $32, %rax
    dec     %rcx
    jnz     .Lz_main
.Lz_tail:
    mov     %r12, %rcx
    and     $3, %rcx
    jz      .Lz_done
.Lz_tloop:
    vmovsd  %xmm0, (%rax)
    add     $8, %rax
    dec     %rcx
    jnz     .Lz_tloop
.Lz_done:

    # --- Outer loop: for i in 0..n-1 ---
    test    %r13, %r13
    jz      .Ldone
    mov     %r14, %rdx           # rdx = pointer to current row of A

.Louter:
    # Broadcast r[i]
    vmovsd  (%r11), %xmm5
    vbroadcastsd %xmm5, %ymm5    # ymm5 = [r[i], r[i], r[i], r[i]]
    add     $8, %r11

    # q accumulator for this row
    vxorpd  %ymm0, %ymm0, %ymm0

    # Pointers for inner loop
    mov     %rdx, %rsi           # rsi → A[i*m + 0]
    mov     %r15, %rcx           # rcx → s[0]
    mov     %rbx, %r8            # r8  → p[0]

    # Vectorized inner loop: 4 doubles per iteration
    mov     %r12, %rax
    shr     $2, %rax
    jz      .Linner_done
.Linner:
    vmovupd (%rsi), %ymm1        # ymm1 = A[i*m+j .. j+3]
    vmovupd (%r8),  %ymm2        # ymm2 = p[j..j+3]
    vmovupd (%rcx), %ymm3        # ymm3 = s[j..j+3]
    vmulpd  %ymm5, %ymm1, %ymm4  # ymm4 = r[i] * A
    vaddpd  %ymm4, %ymm3, %ymm3  # ymm3 = s + r[i]*A
    vmovupd %ymm3, (%rcx)        # store updated s
    vmulpd  %ymm1, %ymm2, %ymm4  # ymm4 = A * p
    vaddpd  %ymm4, %ymm0, %ymm0  # q_acc += A * p

    add     $32, %rsi
    add     $32, %rcx
    add     $32, %r8
    dec     %rax
    jnz     .Linner
.Linner_done:

    # Scalar tail: remaining m%4 elements
    mov     %r12, %rax
    and     $3, %rax
    jz      .Ltail_done
.Ltail:
    vmovsd  (%rsi), %xmm1        # A[j]
    vmulsd  %xmm5, %xmm1, %xmm3  # r[i] * A[j]
    addsd   (%rcx), %xmm3        # s[j] + r[i]*A[j]
    movsd   %xmm3, (%rcx)        # store s[j]
    vmulsd  (%r8), %xmm1, %xmm1  # A[j] * p[j]
    addsd   %xmm1, %xmm0         # q_acc[0] += A[j]*p[j] (legacy: no YMM upper zeroing)

    add     $8, %rsi
    add     $8, %rcx
    add     $8, %r8
    dec     %rax
    jnz     .Ltail
.Ltail_done:

    # --- Horizontal sum: ymm0 = [a, b, c, d] → a+b+c+d ---
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vextractf128 $0, %ymm0, %xmm2   # xmm2 = [a, b]
    vaddpd     %xmm1, %xmm2, %xmm2  # xmm2 = [a+c, b+d]
    movhlps    %xmm2, %xmm1         # xmm1 low = b+d
    addsd      %xmm2, %xmm1         # xmm1 low = (a+c) + (b+d)

    # Store q[i]
    vmovsd  %xmm1, (%r10)
    add     $8, %r10

    # Advance to next row
    mov     %rsi, %rdx
    dec     %r13
    jnz     .Louter
.Ldone:

    # Epilogue
    pop     %rbx
    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size bicg, .-bicg
