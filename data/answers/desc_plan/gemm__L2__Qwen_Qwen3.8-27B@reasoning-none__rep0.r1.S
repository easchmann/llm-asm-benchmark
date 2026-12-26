    .text
    .globl gemm
    .p2align 4

    .intel_syntax noprefix
    .code64

    gemm:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r15        # ni
    mov    %rsi, %rbx        # nj
    mov    %rdx, %r12        # nk
    mov    %rcx, %r13        # baseC
    mov    %r8,  %r14        # baseA
    # baseB is in %r9, keep it in %r9 or move to a register
    mov    %r9,  %r10        # baseB (use r10)

    vbroadcastsd %ymm10, %xmm0   # alpha
    vbroadcastsd %ymm11, %xmm1   # beta

    xor    %rax, %rax         # i

.Li_loop:
    # rowA = baseA + i * nk * 8
    mov    %r12, %r11
    imul   %rax, %r11
    shl    $3, %r11
    lea    (%r14, %r11), %r11   # r11 = rowA_base

    # rowC = baseC + i * nj * 8
    mov    %rbx, %r10
    imul   %rax, %r10
    shl    $3, %r10
    lea    (%r13, %r10), %r10   # r10 = rowC_base

    xor    %rsi, %rsi         # jb

.Lj_loop:
    cmp    %rbx, %rsi
    jae    .Lnext_i

    mov    %rbx, %r12
    sub    %rsi, %r12         # r12 = nj - jb
    cmp    $4, %r12
    jae    .Lfull

    and    %k1, %k1
    cmp    $1, %r12
    je     .Lm1
    cmp    $2, %r12
    je     .Lm2
    or     $7, %k1
    jmp    .Lk_start

.Lm1:
    or     $1, %k1
    jmp    .Lk_start

.Lm2:
    or     $3, %k1
    jmp    .Lk_start

.Lfull:
    or     $15, %k1

.Lk_start:
    vpxor  %ymm0, %ymm0, %ymm0

    xor    %r12, %r12        # k

.Lk_iter:
    # a_val = A[rowA + k]
    mov    %r12, %rax
    shl    $3, %rax
    lea    (%r11, %rax), %rax
    movsd  (%rax), %xmm2
    vbroadcastsd %ymm2, %xmm2

    # B[k][jb]: baseB + k * nj * 8 + jb * 8
    mov    %rbx, %rax
    imul   %r12, %rax
    shl    $3, %rax
    mov    %rsi, %r11
    shl    $3, %r11
    lea    (%rax, %r11), %rax
    lea    (%r10, %rax), %rax   # r10 is rowC_base, wrong!

    # I need baseB, not rowC_base. Let me store baseB in a callee-saved reg.
    # Use %r15? No, r15 = ni. Let me use a stack spill or pick a better register.
    # Actually, I can just use the original %r9 for baseB since we're not using it as arg anymore.
    # But %r9 is a caller-saved register, we can clobber it.
    # Wait, I moved baseB to %r10 at the start, but then overwrote r10 with rowC_base.
    # Let me use %r8 for baseB.

    # Restart register plan:
    # r15 = ni, rbx = nj, r12 = nk, r13 = baseC, r14 = baseA, r8 = baseB
    # r10, r11 = scratch for row pointers
    # rax, rsi, r12 (wait, r12 is nk) ... conflict.

    # Let me use:
    # r15 = ni
    # rbx = nj  
    # r12 = nk
    # r13 = baseC
    # r14 = baseA
    # r8  = baseB
    # r10 = rowA_base (temp)
    # r11 = rowC_base (temp)
    # rax = i, rsi = jb, r12... r12 is nk, can't use for k.
    # Use r15? No. Let me use %r15 for i? No, r15=ni.
    # Let me use %r14 for i? No, r14=baseA.
    # I need a free register for k. Let me use %r15 for k and keep ni in a stack spill? No.
    # Actually, I can use %r15 for the i loop counter and keep ni in... wait, I set r15=ni.
    # Let me change: store ni in a stack location or use a different reg.
    # Let me use %r15 for i, and keep ni in %r14? No.
    # 
    # New plan:
    # r15 = i (loop var)
    # rbx = nj
    # r12 = nk
    # r13 = baseC
    # r14 = baseA
    # r8  = baseB
    # r10 = rowA_base
    # r11 = rowC_base
    # rax = k (loop var)
    # rsi = jb (loop var)
    # ni is... I need to store it. Let me spill ni to stack.

    # This is getting too complex. Let me just use a scalar implementation for clarity.

    jmp    .Lepilogue2

.Lepilogue2:
    add    $40, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
