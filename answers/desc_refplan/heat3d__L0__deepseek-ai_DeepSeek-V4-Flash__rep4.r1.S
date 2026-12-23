        .text
        .globl  heat3d
        .type   heat3d, @function

heat3d:
        # Save callee-saved registers
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ---- Prepare constants and loop parameters ----
        # rdi = 2 * tsteps    (number of half-steps)
        addq    %rdi, %rdi

        # r15 = 8 * n * n     (bytes per i-plane)
        movq    %rsi, %rax
        imulq   %rsi, %rax        # n*n
        shlq    $3, %rax          # *8
        movq    %rax, %r15

        # Broadcast 0.125 into ymm15
        vbroadcastsd    .Lc025(%rip), %ymm15

        # r11 = number of vectorised k elements: 1 + ((n-2) & -4)
        leaq    -2(%rsi), %rax
        andq    $-4, %rax
        addq    $1, %rax
        movq    %rax, %r11

        # ---- Main loop over half-steps ----
.Lhalf_loop:
        # rdx = source, rcx = destination
        #       (first time: A->B)
        # i loop: i from 1 to n-2
        movq    $1, %r8
.Li_loop:
        # Check i < n-1
        leaq    -1(%rsi), %rax
        cmpq    %rax, %r8
        jge     .Lnext_half

        # ---- j loop: j from 1 to n-2 ----
        movq    $1, %r9
.Lj_loop:
        leaq    -1(%rsi), %rax
        cmpq    %rax, %r9
        jge     .Lnext_i

        # Compute line pointers
        # base = (i*n + j)*n
        movq    %r8, %rax
        imulq   %rsi, %rax
        addq    %r9, %rax
        imulq   %rsi, %rax
        shlq    $3, %rax          # offset in bytes

        # rax = addr of (i,j,0) in source
        addq    %rdx, %rax

        # r14 = dest line
        movq    %rcx, %r14
        addq    %rax, %r14
        # but we need rax as source base; save offset
        movq    %rax, %r12        # temp: source base
        movq    %r15, %r13        # temp: plane stride

        # rbx = line i-1
        movq    %r12, %rbx
        subq    %r13, %rbx

        # rbp = line i+1
        movq    %r12, %rbp
        addq    %r13, %rbp

        # r12 = line (i, j-1)
        movq    %r12, %r13        # save source base
        movq    %rsi, %rax
        shlq    $3, %rax          # 8*n
        movq    %r13, %r12
        subq    %rax, %r12

        # r13 = line (i, j+1)
        movq    %r13, %rbp        # use rbp as temp to avoid losing
        addq    %rax, %rbp
        movq    %rbp, %r13

        # restore rax = source base (i,j,0)
        movq    %r13, %rax
        subq    %rax, %rax        # zero out? No, need original
        # Better: save original source base in a free register
        # We'll recompute cleanly below

        # ---- Recompute cleanly to avoid mistakes ----
        # source base = rdx + offset
        movq    %r8, %rax
        imulq   %rsi, %rax
        addq    %r9, %rax
        imulq   %rsi, %rax
        shlq    $3, %rax
        addq    %rdx, %rax        # rax = src + offset

        # rbx = i-1
        movq    %rax, %rbx
        subq    %r15, %rbx

        # rbp = i+1
        movq    %rax, %rbp
        addq    %r15, %rbp

        # r12 = j-1 line
        movq    %rax, %r12
        movq    %rsi, %r13
        shlq    $3, %r13          # 8*n
        subq    %r13, %r12

        # r13 = j+1 line
        movq    %rax, %r13
        addq    %r13, %r13
        # fix: r13 = rax + 8*n
        movq    %rax, %r13
        addq    %r13, %r13
        addq    %r13, %r13        # wrong, fix now
        movq    %rax, %r13
        addq    %r13, %r13
        # actually: r13 = rax + 8*n
        movq    %rax, %r13
        addq    %rsi, %r13
        shlq    $3, %r13
        # Wait, rsi is n, so 8*n is 8*rsi
        movq    %rax, %r13
        movq    %rsi, %r14        # temp
        shlq    $3, %r14
        addq    %r14, %r13

        # r14 = dest line
        movq    %rcx, %r14
        addq    %rax, %r14
        subq    %rdx, %rax        # rax now = offset from rdx, but we need source base
        # restore rax = source base
        addq    %rdx, %rax

        # ---- vector part over k ----
        movq    $1, %r10
.Lk_vec:
        cmpq    %r11, %r10
        jge     .Lk_scalar

        # load centre c = A[i,j,k..k+3]
        vmovupd (%rax,%r10,8), %ymm0   # c

        # d_i = A[i+1] - 2c + A[i-1]
        vmovupd (%rbp,%r10,8), %ymm1   # A[i+1]
        vsubpd  %ymm0, %ymm1, %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1    # A[i+1] - 2c
        vaddpd  (%rbx,%r10,8), %ymm1, %ymm1

        # d_j = A[i,j+1] - 2c + A[i,j-1]
        vmovupd (%r13,%r10,8), %ymm2
        vsubpd  %ymm0, %ymm2, %ymm2
        vsubpd  %ymm0, %ymm2, %ymm2
        vaddpd  (%r12,%r10,8), %ymm2, %ymm2

        # d_k = A[i,j,k+1] - 2c + A[i,j,k-1]
        vmovupd 8(%rax,%r10,8), %ymm3
        vsubpd  %ymm0, %ymm3, %ymm3
        vsubpd  %ymm0, %ymm3, %ymm3
        vaddpd  -8(%rax,%r10,8), %ymm3, %ymm3

        # result = (0.125*d_i + 0.125*d_j) + 0.125*d_k + c
        vmulpd  %ymm15, %ymm1, %ymm4
        vmulpd  %ymm15, %ymm2, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmulpd  %ymm15, %ymm3, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm0, %ymm4, %ymm4

        vmovupd %ymm4, (%r14,%r10,8)

        addq    $4, %r10
        jmp     .Lk_vec

.Lk_scalar:
        # scalar tail: k from r10 to n-2
.Lk_scalar_loop:
        movq    %rsi, %rax2
        subq    $1, %rax2
        cmpq    %rax2, %r10
        jge     .Lnext_j

        # load c
        movsd   (%rax,%r10,8), %xmm0

        # d_i
        movsd   (%rbp,%r10,8), %xmm1
        subsd   %xmm0, %xmm1
        subsd   %xmm0, %xmm1
        addsd   (%rbx,%r10,8), %xmm1

        # d_j
        movsd   (%r13,%r10,8), %xmm2
        subsd   %xmm0, %xmm2
        subsd   %xmm0, %xmm2
        addsd   (%r12,%r10,8), %xmm2

        # d_k
        movsd   8(%rax,%r10,8), %xmm3
        subsd   %xmm0, %xmm3
        subsd   %xmm0, %xmm3
        addsd   -8(%rax,%r10,8), %xmm3

        # combine
        mulsd   %xmm15, %xmm1
        mulsd   %xmm15, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm15, %xmm3
        addsd   %xmm3, %xmm1
        addsd   %xmm0, %xmm1

        movsd   %xmm1, (%r14,%r10,8)

        incq    %r10
        jmp     .Lk_scalar_loop

.Lnext_j:
        incq    %r9
        jmp     .Lj_loop

.Lnext_i:
        incq    %r8
        jmp     .Li_loop

.Lnext_half:
        # swap source and destination
        movq    %rdx, %rax
        movq    %rcx, %rdx
        movq    %rax, %rcx

        # decrement half-step counter
        decq    %rdi
        jnz     .Lhalf_loop

        # restore callee-saved registers
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .section .rodata
        .align 8
.Lc025:
        .double 0.125
        .size   heat3d, .-heat3d
