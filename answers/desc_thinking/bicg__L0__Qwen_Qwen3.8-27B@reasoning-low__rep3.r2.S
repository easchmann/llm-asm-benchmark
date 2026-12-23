    .text
    .globl bicg
    .type bicg, @function

bicg:
    mov     8(%rsp), %r11        # save r pointer (7th arg) before touching rsp
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10
    push    %r11
    push    %rbx

    mov     %rdi, %r12           # m
    mov     %rsi, %r13           # n
    mov     %rdx, %r14           # A
    mov     %rcx, %r15           # s
    mov     %r8, %r10            # q
    mov     %r9, %rbx            # p

    # --- Zero s[0..m-1] ---
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %r15, %rax
    mov     %r12, %rcx
    shr     $2, %rcx
.Lzl:
    vmovupd %ymm0, (%rax)
    add     $32, %rax
    dec     %rcx
    jnz     .Lzl
    mov     %r12, %rcx
    and     $3, %rcx
    je      .Lzd
.Lzt:
    vmovsd  %xmm0, (%rax)
    add     $8, %rax
    dec     %rcx
    jnz     .Lzt
.Lzd:

    # --- Outer loop over rows ---
    test    %r13, %r13
    je      .Lend
    mov     %r14, %rdx           # rdx = row pointer (starts at A)

.Louter:
    vbroadcastsd (%r11), %ymm5   # ymm5 = r[i] broadcast
    add     $8, %r11

    vxorpd  %ymm0, %ymm0, %ymm0  # ymm0 = q accumulator

    mov     %rdx, %rsi           # rsi = pointer into A row
    mov     %r15, %rcx           # rcx = pointer into s
    mov     %rbx, %r8            # r8  = pointer into p
    mov     %r12, %rax
    shr     $2, %rax             # rax = m/4

.Linner:
    vmovupd (%rsi), %ymm1        # ymm1 = A[i*m + j..j+3]
    vmovupd (%r8), %ymm2         # ymm2 = p[j..j+3]
    vmovupd (%rcx), %ymm3        # ymm3 = s[j..j+3]
    vmulpd  %ymm5, %ymm1, %ymm4  # ymm4 = r[i] * A[...]
    vaddpd  %ymm4, %ymm3, %ymm3  # ymm3 = s[...] + r[i]*A[...]
    vmovupd %ymm3, (%rcx)        # store s
    vmulpd  %ymm1, %ymm2, %ymm4  # ymm4 = A[...] * p[...]
    vaddpd  %ymm4, %ymm0, %ymm0  # q_acc += A[...] * p[...]

    add     $32, %rsi
    add     $32, %rcx
    add     $32, %r8
    dec     %rax
    jnz     .Linner

    # --- Tail: m%4 remaining elements ---
    mov     %r12, %rax
    and     $3, %rax
    je      .Ltail_done
.Ltail:
    vmovsd  (%rsi), %xmm1        # xmm1 = A[j]
    vmulsd  %xmm5, %xmm1, %xmm3  # xmm3 = A[j] * r[i]
    movsd   (%rcx), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx)
    vmulsd  (%r8), %xmm1, %xmm1  # xmm1 = A[j] * p[j]
    vaddsd  %xmm1, %xmm0, %xmm0  # q_acc += A[j] * p[j]
    add     $8, %rsi
    add     $8, %rcx
    add     $8, %r8
    dec     %rax
    jnz     .Ltail
.Ltail_done:

    # --- Horizontal reduction of ymm0 = [a, b, c, d] ---
    vpshufd  $0x4e, %ymm0, %ymm1   # ymm1 = [c, d, a, b]
    vaddpd   %ymm1, %ymm0, %ymm0   # ymm0 = [a+c, b+d, a+c, b+d]
    vextractf128 $0, %ymm0, %xmm0  # xmm0 = [a+c, b+d]
    movhlps  %xmm0, %xmm1          # xmm1 low = b+d
    addsd    %xmm0, %xmm1          # xmm1 low = (a+c) + (b+d)

    # --- Store q[i] ---
    vmovsd  %xmm1, (%r10)
    add     $8, %r10

    # --- Advance to next row ---
    mov     %rsi, %rdx           # rsi is already at start of next row
    dec     %r13
    jnz     .Louter
.Lend:

    # --- Epilogue ---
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
