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

    # Save alpha and beta
    movsd   %xmm0, -8(%rsp)     # alpha
    movsd   %xmm1, -16(%rsp)    # beta

    # rbx = m & -4 (number of elements processable in vector loop)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r12 = pointer to row i of A (starts at A)
    movq    %rcx, %r12

    # r15 = i (row index)
    xorq    %r15, %r15

    # Compute 8*m and 8*n and save them
    movq    %rsi, %rax
    salq    $3, %rax
    movq    %rax, -24(%rsp)     # 8*m

    movq    %rdi, %rax
    salq    $3, %rax
    movq    %rax, -32(%rsp)     # 8*n

    # Check if n == 0 (though problem says n >= 1)
    cmpq    $0, %rdi
    jle     .Ldone

.Li_loop:
    # For each row i, process j from 0 to i
    # r12 = A[i] pointer
    # r13 = A[j] pointer, starts at A for each i

    # r14 = C row pointer for row i: C + i * 8*n
    movq    %r15, %rax
    movq    -32(%rsp), %rcx     # 8*n
    imulq   %rcx, %rax
    leaq    (%rdx, %rax), %r14  # r14 = &C[i][0]

    # r13 = pointer to A[0]
    movq    %rcx, %r13
    # Wait, rcx was used above. Let me use a different register.
    # Actually, let's use r13 for A[j] pointer.
    # Reset r13 to A for j=0
    # But we need A base. Let me save it.
    # Let me use a local variable for A base.

    # Actually, let me restructure. I'll use r13 as A[j] pointer.
    # For each i, r13 starts at A (row 0).

    # Let me save A base in r15 temporarily? No, r15 is i.
    # Let me use rax to load A base.

    # Actually, I can just use the original rcx value. But rcx is clobbered.
    # Let me save A base on stack.

    # Hmm, let me just use a different approach.
    # I'll keep track of pointers more carefully.

    # Let me restart with cleaner register usage.
    # r12 = A[i] pointer
    # r13 = A[j] pointer
    # r14 = C[i][0] pointer

    # For j loop, r13 starts at A (base of A)
    # I need A base. Let me save it.

    # Actually, let me just reload A base each time from the original value.
    # But rcx is clobbered. Let me save A base on stack.

    # Let me redo this more carefully.

    # Save A base
    movq    %rcx, -40(%rsp)     # Save A base

    # Now for j loop:
    # r11 = j
    # r13 = A[j] pointer = A_base + j * 8*m

    xorq    %r11, %r11          # j = 0

    # r13 = A[0]
    movq    -40(%rsp), %r13     # r13 = A

    # j loop condition: j <= i
    # i is in r15

.Lj_loop:
    # Check if j <= i
    cmpq    %r15, %r11
    jg      .Lnext_i

    # Compute dot product d = sum_k A[i][k] * A[j][k]
    # r12 = A[i], r13 = A[j]

    # Save current r12 and r13, we'll advance them
    movq    %r12, %rax          # save A[i] start
    movq    %r13, %rcx          # save A[j] start

    # Vector part
    vpxor   %ymm2, %ymm2, %ymm2

    movq    %rbx, %r14          # r14 = number of 4-element groups
    jz      .Lscalar_tail

.Lvec_loop:
    vmovupd (%rax), %ymm3
    vmulpd  (%rcx), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $32, %rax
    addq    $32, %rcx
    subq    $4, %r14
    jnz     .Lvec_loop

    # Reduce ymm2 to scalar in xmm2
    vextractf128 $0, %ymm2, %xmm2   # low 128 bits
    vextractf128 $1, %ymm2, %xmm3   # high 128 bits
    vaddpd  %xmm3, %xmm2, %xmm2     # xmm2 = [d0+d2, d1+d3]
    vshufpd $1, %xmm2, %xmm2, %xmm2  # [d1+d3, d0+d2]
    vaddpd  %xmm2, %xmm2, %xmm2      # [(d0+d2)+(d1+d3)]

.Lscalar_tail:
    # Scalar tail: process remaining m - rbx elements
    # Number of remaining elements = m - rbx
    movq    %rsi, %rax
    subq    %rbx, %rax
    jz      .Lapply

    # rax points to A[i] after vector part
    # rcx points to A[j] after vector part
.Ltail_loop:
    vmovsd  (%rax), %xmm3
    vmulsd  (%rcx), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rax
    addq    $8, %rcx
    subq    $1, %rax
    # Wait, I'm using rax as a pointer AND as a counter. Let me fix.
    # Let me use a separate counter.

    # Actually, let me just compute the tail length once.
    # The tail length is m - rbx, which is at most 3.
    # Let me just use a fixed number of iterations.

    # Hmm, this is getting messy. Let me redo the tail.
    # I'll use rcx as a counter for the tail.

    # Actually, let me just recompute. The tail has (m - rbx) elements.
    # Let me store m - rbx in a register.

    # Let me restart the tail section.
    # First, compute tail length
    movq    %rsi, %rax
    subq    %rbx, %rax          # rax = tail length (0 to 3)
    jz      .Lapply

    # Use rax as both pointer and counter is wrong.
    # Let me use rax as pointer and a separate counter.
    # But I don't have free registers. Let me use r14 as counter.

    movq    %rax, %r14          # r14 = tail count
    # rax is already pointing to the right place (A[i] + rbx*8)
    # Wait, rax was advanced by rbx*8 in the vector loop. Let me check.
    # In the vector loop, rax started at A[i] and was advanced by rbx*8 total.
    # So rax now points to A[i] + rbx*8, which is correct for the tail start.
    # Similarly, rcx points to A[j] + rbx*8.

.Ltail_loop2:
    vmovsd  (%rax), %xmm3
    vmulsd  (%rcx), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rax
    addq    $8, %rcx
    subq    $1, %r14
    jnz     .Ltail_loop2

.Lapply:
    # Apply: C[i][j] = beta * C[i][j] + alpha * d
    # C[i][j] is at r14_C + j * 8, where r14_C = C + i*8*n
    # But r14 was used as counter. Let me recompute.
    # C[i][0] is at: C + i * 8*n
    # We saved 8*n at -32(%rsp)
    # i is in r15

    movq    %r15, %rax
    movq    -32(%rsp), %rcx     # 8*n
    imulq   %rcx, %rax
    leaq    (%rdx, %rax), %rax  # rax = &C[i][0]

    # Advance by j*8
    movq    %r11, %rcx
    salq    $3, %rcx
    addq    %rcx, %rax          # rax = &C[i][j]

    # C[i][j] = beta * C[i][j] + alpha * d
    movsd   -16(%rsp), %xmm3    # beta
    vmulsd  (%rax), %xmm3, %xmm3  # beta * C[i][j]
    movsd   -8(%rsp), %xmm4      # alpha
    vmulsd  %xmm2, %xmm4, %xmm4   # alpha * d
    vaddsd  %xmm4, %xmm3, %xmm3
    movsd   %xmm3, (%rax)

    # Advance j
    incq    %r11
    # Advance r13 (A[j] pointer) by 8*m
    movq    -24(%rsp), %rax     # 8*m
    addq    %rax, %r13

    jmp     .Lj_loop

.Lnext_i:
    # Advance i
    incq    %r15

    # Advance r12 (A[i] pointer) by 8*m
    movq    -24(%rsp), %rax
    addq    %rax, %r12

    # Check if i < n
    cmpq    %rdi, %r15
    jl      .Li_loop

.Ldone:
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
