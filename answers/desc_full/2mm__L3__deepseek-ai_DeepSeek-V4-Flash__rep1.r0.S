        .text
        .globl  mm2
        .type   mm2, @function

mm2:
        # Save callee-saved registers
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        subq    $8, %rsp   # align stack to 16 after pushes (6*8+8)
        
        # Parameters:
        # rdi = ni, rsi = nj, rdx = nk, rcx = nl
        # xmm0 = alpha, xmm1 = beta
        # r8  = tmp, r9 = A, stack+8 = B, stack+16 = C, stack+24 = D
        
        # Load B, C, D addresses from stack
        movq    16(%rsp), %r10   # B
        movq    24(%rsp), %r11   # C
        movq    32(%rsp), %r12   # D

        # Preserve loop counters in registers:
        # r13 = i, r14 = j, r15 = k
        # We'll use rax, rbx, rcx, rdx as temps

        # Step 1: tmp = alpha * (A * B)
        xorl    %r13d, %r13d     # i = 0
.Li_loop:
        cmpq    %rdi, %r13
        jge     .Lend_i

        xorl    %r14d, %r14d     # j = 0
.Lj_loop:
        cmpq    %rsi, %r14
        jge     .Lend_j

        # compute tmp[i*nj + j] = sum_{k} alpha * A[i*nk+k] * B[k*nj+j]
        vxorpd  %ymm2, %ymm2, %ymm2   # accumulator (possibly use ymm for partial sums)
        xorl    %r15d, %r15d     # k = 0
.Lk_loop:
        cmpq    %rdx, %r15
        jge     .Lend_k

        # load A[i*nk + k] and B[k*nj + j]
        movq    %r13, %rax
        imulq   %rdx, %rax       # i*nk
        addq    %r15, %rax       # + k
        leaq    (%r9,%rax,8), %rax   # address of A element
        vmovsd  (%rax), %xmm3

        movq    %r15, %rax
        imulq   %rsi, %rax       # k*nj
        addq    %r14, %rax       # + j
        leaq    (%r10,%rax,8), %rax   # address of B element
        vmovsd  (%rax), %xmm4

        vmulsd  %xmm4, %xmm3, %xmm3   # product
        vaddsd  %xmm3, %xmm2, %xmm2   # accumulate

        incq    %r15
        jmp     .Lk_loop
.Lend_k:

        # Multiply by alpha
        vmulsd  %xmm0, %xmm2, %xmm2

        # Store to tmp[i*nj + j]
        movq    %r13, %rax
        imulq   %rsi, %rax
        addq    %r14, %rax
        leaq    (%r8,%rax,8), %rax
        vmovsd  %xmm2, (%rax)

        incq    %r14
        jmp     .Lj_loop
.Lend_j:
        incq    %r13
        jmp     .Li_loop
.Lend_i:

        # Step 2: D = alpha * (A*B) * C + beta * D 
        # i.e., D = tmp * C + beta * D

        xorl    %r13d, %r13d     # i = 0
.Li2_loop:
        cmpq    %rdi, %r13
        jge     .Lend_i2

        xorl    %r14d, %r14d     # l = 0 (column in D and C)
.Ll2_loop:
        cmpq    %rcx, %r14
        jge     .Lend_l2

        # compute sum = sum_{j} tmp[i*nj+j] * C[j*nl+l]
        vxorpd  %ymm2, %ymm2, %ymm2
        xorl    %r15d, %r15d     # j = 0
.Lj2_loop:
        cmpq    %rsi, %r15
        jge     .Lend_j2

        # tmp[i*nj + j]
        movq    %r13, %rax
        imulq   %rsi, %rax
        addq    %r15, %rax
        leaq    (%r8,%rax,8), %rax
        vmovsd  (%rax), %xmm3

        # C[j*nl + l]
        movq    %r15, %rax
        imulq   %rcx, %rax
        addq    %r14, %rax
        leaq    (%r11,%rax,8), %rax
        vmovsd  (%rax), %xmm4

        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

        incq    %r15
        jmp     .Lj2_loop
.Lend_j2:

        # D[i*nl + l] = sum + beta * D_old[i*nl + l]
        movq    %r13, %rax
        imulq   %rcx, %rax
        addq    %r14, %rax
        leaq    (%r12,%rax,8), %rax
        vmovsd  (%rax), %xmm3   # load old D
        vmulsd  %xmm1, %xmm3, %xmm3   # beta * D_old
        vaddsd  %xmm2, %xmm3, %xmm3   # + sum
        vmovsd  %xmm3, (%rax)   # store

        incq    %r14
        jmp     .Ll2_loop
.Lend_l2:
        incq    %r13
        jmp     .Li2_loop
.Lend_i2:

        # Restore registers and return
        addq    $8, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm2, .-mm2
