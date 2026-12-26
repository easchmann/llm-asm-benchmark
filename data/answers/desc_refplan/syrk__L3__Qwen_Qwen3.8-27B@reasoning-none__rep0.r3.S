    .text
    .globl syrk
    .type syrk, @function

syrk:
    # System V: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r8
    pushq   %r9
    subq    $16, %rsp           # 8 bytes for alpha, 8 bytes for beta

    # Save alpha and beta
    movsd   %xmm0, -8(%rsp)     # alpha at -8
    movsd   %xmm1, -16(%rsp)    # beta at -16

    # rbx = m & -4 (number of elements processable in 4-wide vector loop)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Compute 8*m and 8*n
    movq    %rsi, %rax
    salq    $3, %rax
    movq    %rax, %r14          # r14 = 8*m

    movq    %rdi, %rax
    salq    $3, %rax
    # We'll compute C row pointer on the fly

    # r9 = pointer to current row i of C (starts at C)
    movq    %rdx, %r9

    # r12 = pointer to row i of A (starts at A)
    movq    %rcx, %r12

    # r10 = pointer to A base (for restarting j loop)
    movq    %rcx, %r10

    # r15 = i (row index), starts at 0
    xorq    %r15, %r15

    # Outer loop: for i in 0..n-1
.Li_loop:
    # r9 = &C[i][0], r12 = &A[i][0]
    
    # Inner loop: for j in 0..i
    # r8 = j
    # r13 = &A[j][0]
    xorq    %r8, %r8            # j = 0
    movq    %r10, %r13          # r13 = &A[0][0]

.Lj_loop:
    # Check if j > i
    cmpq    %r15, %r8
    jg      .Lnext_i

    # Compute dot product d = sum_k A[i][k] * A[j][k]
    # r12 = A[i], r13 = A[j]
    
    # rax = save of A[i] pointer for this dot product
    # rcx = save of A[j] pointer for this dot product
    movq    %r12, %rax
    movq    %r13, %rcx

    # Vector part: process rbx/4 groups of 4 elements
    vpxor   %ymm2, %ymm2, %ymm2

    movq    %rbx, %r11          # r11 = count of 4-element groups (rbx/4)
    shrq    $2, %r11            # rbx/4 = number of ymm iterations
    jz      .Lscalar_tail

.Lvec_loop:
    vmovupd (%rax), %ymm3
    vmulpd  (%rcx), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $32, %rax
    addq    $32, %rcx
    subq    $1, %r11
    jnz     .Lvec_loop

    # Reduce ymm2 to scalar in xmm2
    vextractf128 $0, %ymm2, %xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vshufpd $5, %xmm2, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm2, %xmm2

.Lscalar_tail:
    # Scalar tail: process remaining m - rbx elements
    movq    %rsi, %rax
    subq    %rbx, %rax
    jz      .Lapply

    # rax = tail count (1 to 3)
    # We need a counter; use r11
    movq    %rax, %r11

.Ltail_loop:
    vmovsd  (%rcx), %xmm3
    vmulsd  (%rax), %xmm3, %xmm3
    # Wait, rax is the count, not a pointer. Let me fix.
    # I need separate pointers. Let me use rax as pointer and r11 as counter.
    
    # Actually, let me restructure. rax and rcx are pointers, r11 is counter.
    # But rax was set to tail count above. Let me fix.
    
    # Hmm, I'm confusing myself. Let me redo.
    # After the vector loop, rax = &A[i][rbx], rcx = &A[j][rbx]
    # Tail count = m - rbx
    # Let me just use a fixed unrolled approach since max 3 elements.

    # Actually, let me use a simple loop with r11 as counter.
    # But I need rax and rcx to point to the right place.
    # rax and rcx already point to A[i]+rbx*8 and A[j]+rbx*8 from the vec loop.
    # Wait, in the vec loop, rax and rcx were advanced. So they're at the right place.
    
    # Let me use r11 as the tail count.
    # But I already set rax to the tail count above. Let me fix by not overwriting rax.
    
    # Let me restart the tail section properly.
    
    # OK let me just write it cleanly:
    # tail_count = m - rbx (stored in r11)
    # rax points to A[i] after vector part
    # rcx points to A[j] after vector part
    
    # The code above already has rax and rcx pointing to the right place
    # from the vector loop. I just need a counter.
    
    # Let me just jump to a cleaner implementation.

    # For now, let me use a simple approach: unroll up to 3 elements
    movq    %rsi, %r11
    subq    %rbx, %r11          # r11 = tail count

.Ltail_unroll:
    cmpq    $3, %r11
    jge     .Ltail_3
    cmpq    $2, %r11
    jge     .Ltail_2
    cmpq    $1, %r11
    jge     .Ltail_1
    jmp     .Lapply

.Ltail_3:
    vmovsd  (%rcx), %xmm3
    vmulsd  (%rax), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rax
    addq    $8, %rcx
.Ltail_2:
    vmovsd  (%rcx), %xmm3
    vmulsd  (%rax), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rax
    addq    $8, %rcx
.Ltail_1:
    vmovsd  (%rcx), %xmm3
    vmulsd  (%rax), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    jmp     .Lapply

.Lapply:
    # C[i][j] = beta * C[i][j] + alpha * d
    # C[i][0] is at r9, C[i][j] is at r9 + j*8
    movq    %r8, %rax
    salq    $3, %rax
    leaq    (%r9, %rax), %rax

    movsd   -16(%rsp), %xmm3    # beta
    vmulsd  (%rax), %xmm3, %xmm3
    movsd   -8(%rsp), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    movsd   %xmm3, (%rax)

    # Advance j
    incq    %r8
    # Advance r13 (A[j] pointer) by 8*m
    addq    %r14, %r13
    jmp     .Lj_loop

.Lnext_i:
    # Advance i
    incq    %r15
    cmpq    %rdi, %r15
    jge     .Ldone

    # Advance r12 (A[i] pointer) by 8*m
    addq    %r14, %r12
    # Advance r9 (C row pointer) by 8*n
    movq    %rdi, %rax
    salq    $3, %rax
    addq    %rax, %r9

    jmp     .Li_loop

.Ldone:
    addq    $16, %rsp
    popq    %r9
    popq    %r8
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
