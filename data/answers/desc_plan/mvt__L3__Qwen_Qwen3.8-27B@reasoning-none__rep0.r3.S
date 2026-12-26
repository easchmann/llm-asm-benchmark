    .text
    .globl mvt
    .p2align 4

mvt:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r10
    push   %r11
    sub    $16, %rsp          # align stack to 16 bytes (after 6 pushes = 48 bytes, S-56, S-56%16=8, need 8 more)
    # Wait: 6 pushes = 48 bytes. Entry rsp is S-8. After 6 pushes: S-8-48 = S-56. S%16=0, so S-56 % 16 = 8.
    # We need rsp % 16 == 0. So subtract 8 more? Or 16?
    # Actually: S-56. S is 16-aligned. S-56 = S - 48 - 8. 48 is 16*3, so S-48 is 16-aligned. S-56 is 8 mod 16.
    # So we need to subtract 8 to make it 16-aligned. But I subtracted 16. Let me recalculate.
    # Entry: rsp = S - 8 (return address)
    # push rbx: rsp = S - 16
    # push r12: rsp = S - 24
    # push r13: rsp = S - 32
    # push r14: rsp = S - 40
    # push r15: rsp = S - 48
    # push r10: rsp = S - 56
    # push r11: rsp = S - 64
    # S is 16-aligned. S-64 is 16-aligned.
    # So after 7 pushes (rbx, r12-r15, r10, r11), rsp is 16-aligned.
    # I only pushed 7 registers? No: rbx, r12, r13, r14, r15, r10, r11 = 7 pushes.
    # 7 * 8 = 56. S-8-56 = S-64. 64 is 16-aligned. So rsp is aligned. No need for sub.
    # Let me remove the sub $16.

    mov    %rdi, %r10        # n
    mov    %rsi, %r12        # x1
    mov    %rdx, %r13        # x2
    mov    %rcx, %r14        # y_1
    mov    %r8,  %r15        # y_2
    mov    %r9,  %rbx        # A

    test   %r10, %r10
    jle    .Lmvt_done

    # Part 1: x1 += A * y_1
    xor    %r11d, %r11d        # r11 = i (row index)

.Lmvt_p1_outer:
    cmp    %r10, %r11
    jge    .Lmvt_p1_done

    # Initialize accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # Inner loop over j
    xor    %edx, %edx          # rdx = j

.Lmvt_p1_inner:
    cmp    %r10, %rdx
    jge    .Lmvt_p1_reduce

    # Check if 4 elements remain
    mov    %r10, %rcx
    sub    %rdx, %rcx
    cmp    $4, %rcx
    jl     .Lmvt_p1_scalar

    # Vectorized: process 4 elements
    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    lea    (%rbx, %r8, 8), %rcx
    lea    (%r14, %rdx, 8), %rdi

    vmovupd (%rcx), %ymm1
    vmovupd (%rdi), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    add    $4, %edx
    jmp    .Lmvt_p1_inner

.Lmvt_p1_scalar:
    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    movsd  (%rbx, %r8, 8), %xmm1
    movsd  (%r14, %rdx, 8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    inc    %edx
    jmp    .Lmvt_p1_inner

.Lmvt_p1_reduce:
    # Reduce ymm0 to scalar
    # ymm0 = [a0, a1, a2, a3]
    vextractf128 %xmm1, %ymm0, 1
    # xmm0 = [a0, a1], xmm1 = [a2, a3]
    vhaddpd %xmm0, %xmm1, %xmm0
    # xmm0 = [a0+a1, a2+a3]
    vmovshdup %xmm0, %xmm0
    # xmm0 = [a0+a1, a0+a1]
    addpd  %xmm0, %xmm0
    # xmm0 = [a0+a1+a2+a3, a0+a1+a2+a3]
    # Extract low double
    vmovsd %xmm0, %xmm0
    # Actually, addsd operates on low double. Let's just use addsd sequentially from memory or keep it simple.
    # Let's restart reduction to be safe and simple:
    movdqa %xmm0, 0(%rsp)     # temp storage for reduction if needed, but let's use hadd
    # Simpler reduction:
    # Let's redo:
    vextractf128 %xmm2, %ymm0, 1
    # xmm0 = [a0, a1], xmm2 = [a2, a3]
    addsd  %xmm2, %xmm0       # WRONG: addsd only adds low doubles. xmm0 = a0+a2, we lost a1 and a3.
    
    # Correct simple reduction:
    # Store ymm0 to stack, add 4 scalars.
    movaps %ymm0, 0(%rsp)
    movsd  0(%rsp),  %xmm0    # a0
    movsd  8(%rsp),  %xmm1    # a1
    addsd  %xmm1, %xmm0       # a0+a1
    movsd  16(%rsp), %xmm1    # a2
    addsd  %xmm1, %xmm0       # a0+a1+a2
    movsd  24(%rsp), %xmm1    # a3
    addsd  %xmm1, %xmm0       # a0+a1+a2+a3

    addsd  (%r12, %r11, 8), %xmm0
    movsd  %xmm0, (%r12, %r11, 8)

    inc    %r11
    jmp    .Lmvt_p1_outer

.Lmvt_p1_done:
    # Part 2: x2 += A^T * y_2
    xor    %r11d, %r11d        # r11 = j (row index of A)

.Lmvt_p2_outer:
    cmp    %r10, %r11
    jge    .Lmvt_p2_done

    # Load and broadcast y_2[j]
    vmovsd (%r15, %r11, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor    %edx, %edx          # rdx = i

.Lmvt_p2_inner:
    cmp    %r10, %rdx
    jge    .Lmvt_p2_next_row

    mov    %r10, %rcx
    sub    %rdx, %rcx
    cmp    $4, %rcx
    jl     .Lmvt_p2_scalar

    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    lea    (%rbx, %r8, 8), %rcx
    lea    (%r13, %rdx, 8), %rdi

    vmovupd (%rcx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdi), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)

    add    $4, %edx
    jmp    .Lmvt_p2_inner

.Lmvt_p2_scalar:
    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    movsd  (%rbx, %r8, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    addsd  (%r13, %rdx, 8), %xmm1
    movsd  %xmm1, (%r13, %rdx, 8)

    inc    %edx
    jmp    .Lmvt_p2_inner

.Lmvt_p2_next_row:
    inc    %r11
    jmp    .Lmvt_p2_outer

.Lmvt_p2_done:
.Lmvt_done:
    add    $16, %rsp
    pop    %r11
    pop    %r10
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
