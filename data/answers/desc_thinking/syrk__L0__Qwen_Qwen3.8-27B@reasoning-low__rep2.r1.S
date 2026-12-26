    .text
    .globl syrk
    .type syrk, @function

syrk:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $48, %rsp

    # Save callee-saved XMM registers (use movupd to avoid alignment issues)
    movupd %xmm14, 32(%rsp)
    movupd %xmm15, 16(%rsp)

    # Cache alpha and beta in callee-saved XMM registers
    movapd %xmm0, %xmm15       # xmm15 = alpha
    movapd %xmm1, %xmm14       # xmm14 = beta

    # Save scalar/pointer arguments
    mov    %rdi, %r12          # n
    mov    %rsi, %r13          # m
    mov    %rdx, %r14          # C
    mov    %rcx, %r15          # A

    # rbp = m * 8  (row stride of A in bytes)
    mov    %r13, %rbp
    shl    $3, %rbp

    # r11 = n * 8  (row stride of C in bytes)
    mov    %r12, %r11
    shl    $3, %r11

    # ── Outer loop: i = 0 … n-1 ──────────────────────────────────────────
    xor    %rdi, %rdi
.Louter:
    cmp    %rdi, %r12
    jae    .Ldone

    # Save base pointer to row i of A:  A + i*m*8
    mov    %rdi, %rax
    imul   %rbp, %rax
    add    %r15, %rax
    mov    %rax, (%rsp)

    # ── Inner loop: j = 0 … i ────────────────────────────────────────────
    xor    %rsi, %rsi
.Linner:
    cmp    %rsi, %rdi
    ja     .Linner_end

    # Pointer to row j of A:  A + j*m*8
    mov    %rsi, %rbx
    imul   %rbp, %rbx
    add    %r15, %rbx

    # Pointer to row i of A (reload)
    mov    (%rsp), %rax

    # ── Dot product: dot = Σ_{k=0}^{m-1} A[i*m+k] * A[j*m+k] ─────────────
    vxorps %ymm2, %ymm2, %ymm2

    # Vectorised part: process 4 doubles per iteration
    mov    %r13, %rcx
    shr    $2, %rcx
.Ldot_avx:
    test   %rcx, %rcx
    jz     .Ldot_rem
    vmovupd (%rax), %ymm0
    vmovupd (%rbx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    add    $32, %rax
    add    $32, %rbx
    dec    %rcx
    jmp    .Ldot_avx

    # Scalar remainder: handle (m mod 4) elements
.Ldot_rem:
    mov    %r13, %rcx
    and    $3, %rcx
.Ldot_rem_loop:
    test   %rcx, %rcx
    jz     .Ldot_done
    movsd  (%rax), %xmm0
    mulsd  (%rbx), %xmm0
    addsd  %xmm0, %xmm2
    add    $8, %rax
    add    $8, %rbx
    dec    %rcx
    jmp    .Ldot_rem_loop

.Ldot_done:
    # Horizontal sum of ymm2 = [s0, s1, s2, s3] → s0+s1+s2+s3
    vextractf128 $1, %ymm2, %xmm3
    vaddpd     %xmm3, %xmm2, %xmm2
    vhaddpd    %xmm2, %xmm2, %xmm2
    # xmm2[0] now holds the full dot product

    # ── Update C[i*n + j] = beta * C[i*n + j] + alpha * dot ──────────────
    mov    %rdi, %rcx
    imul   %r11, %rcx              # rcx = i * n * 8
    lea    (%rcx, %rsi, 8), %r8   # r8  = i*n*8 + j*8
    add    %r14, %r8               # r8  = C + i*n*8 + j*8

    movsd  (%r8), %xmm0
    mulsd  %xmm14, %xmm0           # xmm0 = beta * C[i*n+j]
    mulsd  %xmm15, %xmm2           # xmm2 = alpha * dot
    addsd  %xmm2, %xmm0
    movsd  %xmm0, (%r8)

    inc    %rsi
    jmp    .Linner

.Linner_end:
    inc    %rdi
    jmp    .Louter

.Ldone:
    # Restore callee-saved XMM registers
    movupd 16(%rsp), %xmm15
    movupd 32(%rsp), %xmm14
    add    $48, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size syrk, .-syrk
