    .text
    .globl heat3d
    .p2align 4

    .section .rodata
    .align 32
.Lq0125:
    .quad 0x3FC0000000000000

    .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %r9

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A pointer
    movq    %rcx, %r15      # B pointer

    # 8*n
    movq    %r13, %rbx
    salq    $3, %rbx        # rbx = 8*n

    # 8*n*n
    movq    %r13, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    movq    %rax, %rbp      # rbp = 8*n*n

    # half-steps = 2 * tsteps
    movq    %r12, %r10
    salq    $1, %r10

    # n-1 for loop bounds
    movq    %r13, %r11
    leaq    -1(%r11), %r11  # r11 = n-1 (loop upper bound exclusive: i,j,k < n-1)

.Lhalf_step:
    testq   %r10, %r10
    jle     .Ldone

    movq    $1, %r8
.Li_loop:
    cmpq    %r11, %r8
    jge     .Lend_i

    movq    $1, %r9
.Lj_loop:
    cmpq    %r11, %r9
    jge     .Lend_j

    # offset = ((i*n + j) * n) * 8
    movq    %r8, %rax
    imulq   %r13, %rax      # i*n
    addq    %r9, %rax       # i*n + j
    imulq   %r13, %rax      # (i*n+j)*n
    salq    $3, %rax        # * 8

    # Source and dest line bases
    movq    %r14, %rcx
    addq    %rax, %rcx      # rcx = &A[i,j,0]
    movq    %r15, %rdx
    addq    %rax, %rdx      # rdx = &B[i,j,0]

    # Neighbor line bases
    # A[i-1,j,0] = rcx - rbp
    # A[i+1,j,0] = rcx + rbp
    # A[i,j-1,0] = rcx - rbx
    # A[i,j+1,0] = rcx + rbx

    movq    $1, %r10
.Lk_loop:
    cmpq    %r11, %r10
    jge     .Lend_k

    # k offset in bytes
    movq    %r10, %rax
    salq    $3, %rax        # 8*k

    # Center: A[i,j,k]
    movq    %rcx, %r8
    addq    %rax, %r8
    movupd  %xmm0, (%r8)   # Actually, use movsd for scalar
    # Let me use movsd for scalar loads
    # Reset: I'll use different temporaries
    movq    %rcx, %r8
    addq    %rax, %r8
    movsd   (%r8), %xmm0    # xmm0 = A[i,j,k] (center)

    # A[i+1,j,k]
    movq    %rcx, %r8
    addq    %rbp, %r8
    addq    %rax, %r8
    movsd   (%r8), %xmm1

    # A[i-1,j,k]
    movq    %rcx, %r8
    subq    %rbp, %r8
    addq    %rax, %r8
    movsd   (%r8), %xmm2

    # A[i,j+1,k]
    movq    %rcx, %r8
    addq    %rbx, %r8
    addq    %rax, %r8
    movsd   (%r8), %xmm3

    # A[i,j-1,k]
    movq    %rcx, %r8
    subq    %rbx, %r8
    addq    %rax, %r8
    movsd   (%r8), %xmm4

    # A[i,j,k+1]
    leaq    8(%r8), %r8
    movsd   (%r8), %xmm5

    # A[i,j,k-1]
    leaq    -8(%r8), %r8
    movsd   (%r8), %xmm6

    # Compute:
    # d_i = A[i+1,j,k] - 2*center + A[i-1,j,k]
    # d_j = A[i,j+1,k] - 2*center + A[i,j-1,k]
    # d_k = A[i,j,k+1] - 2*center + A[i,j,k-1]
    # result = 0.125*(d_i + d_j + d_k) + center

    # d_i = xmm1 - 2*xmm0 + xmm2
    movsd   %xmm1, %xmm7
    addsd   %xmm2, %xmm7
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    subsd   %xmm1, %xmm7    # xmm7 = d_i

    # d_j = xmm3 - 2*xmm0 + xmm4
    movsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    subsd   %xmm2, %xmm1    # Wait, xmm2 was d_i's part. Let me use different registers.

    # Let me redo this more carefully with explicit temporaries.
    # I'll use xmm7 as a scratch.

    # Recompute d_i
    # d_i = A[i+1,j,k] + A[i-1,j,k] - 2*center
    # I have: xmm0=center, xmm1=A[i+1], xmm2=A[i-1]
    movsd   %xmm1, %xmm7
    addsd   %xmm2, %xmm7
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    subsd   %xmm1, %xmm7    # xmm7 = d_i

    # d_j = A[i,j+1,k] + A[i,j-1,k] - 2*center
    # xmm3=A[j+1], xmm4=A[j-1]
    movsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm1    # xmm1 = d_j

    # d_k = A[i,j,k+1] + A[i,j,k-1] - 2*center
    # xmm5=A[k+1], xmm6=A[k-1]
    movsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    subsd   %xmm1, %xmm2    # Wait, xmm1 was d_j, I overwrote it. 
    # I need 2*center again. Let me recompute or save center.
    # Actually, I have xmm0 = center still.
    movsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    movsd   %xmm0, %xmm3
    addsd   %xmm0, %xmm3
    subsd   %xmm3, %xmm2    # xmm2 = d_k

    # result = 0.125 * (d_i + d_j + d_k) + center
    # d_i = xmm7, d_j = xmm1, d_k = xmm2
    addsd   %xmm7, %xmm1    # xmm1 = d_i + d_j
    addsd   %xmm2, %xmm1    # xmm1 = d_i + d_j + d_k
    mulsd   .Lq0125(%rip), %xmm1
    addsd   %xmm0, %xmm1    # xmm1 = result

    # Store to B[i,j,k]
    movq    %rdx, %r8
    addq    %rax, %r8       # rax was 8*k, but rax was modified? Let me check.
    # rax was 8*k initially, then I did various things. Let me recompute.
    # Actually, rax was set to 8*k and then I used r8 for addresses. rax should still be 8*k.
    # But I did salq on rax early on, then used r8 for additions. rax should be intact.
    # Wait, I set rax = 8*k, then used r8 = rcx + rax for loads. rax itself wasn't modified after that.
    # But I did: movq %rcx, %r8; addq %rax, %r8 -- this doesn't modify rax. Good.
    # However, later I did leaq 8(%r8), %r8 and leaq -8(%r8), %r8 which modify r8, not rax.
    # So rax should still be 8*k. But let me verify: after the k_loop entry, I set rax = 8*k.
    # Then I use r8 for address computations, leaving rax alone. Yes, rax = 8*k.

    movsd   %xmm1, (%r8)

    incq    %r10
    jmp     .Lk_loop
.Lend_k:
    incq    %r9
    jmp     .Lj_loop
.Lend_j:
    incq    %r8
    jmp     .Li_loop
.Lend_i:
    # Swap source and destination
    xchgq   %r14, %r15
    decq    %r10
    jmp     .Lhalf_step
.Ldone:
    vzeroupper
    popq    %r9
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
