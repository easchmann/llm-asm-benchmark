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

        # Save source base pointer in r13 (we'll reuse it)
        movq    %rdx, %r13
        addq    %rax, %r13        # r13 = source + offset

        # rbx = line i-1
        movq    %r13, %rbx
        subq    %r15, %rbx

        # rbp = line i+1
        movq    %r13, %rbp
        addq    %r15, %rbp

        # r12 = line (i, j-1)
        movq    %r13, %r12
        movq    %rsi, %rax2
        shlq    $3, %rax2         # 8*n
        subq    %rax2, %r12

        # r13 = line (i, j+1)
        movq    %r13, %rax3
        addq    %rax2, %rax3      # r13 is being overwritten, compute in temp
        movq    %rax3, %r13

        # r14 = dest line = rcx + offset
        movq    %rcx, %r14
        movq    %r8, %rax
        imulq   %rsi, %rax
        addq    %r9, %rax
        imulq   %rsi, %rax
        shlq    $3, %rax
        addq    %rax, %r14

        # r13 now holds source base = rax (the computed offset)
        # Fix: r13 was overwritten, set it back
        movq    %rdx, %r13
        movq    %r8, %rax
        imulq   %rsi, %rax
        addq    %r9, %rax
        imulq   %rsi, %rax
        shlq    $3, %rax
        addq    %rax, %r13

        # Recompute rbx, rbp, r12, r13 (which we just fixed)
        movq    %r13, %rbx
        subq    %r15, %rbx        # i-1
        movq    %r13, %rbp
        addq    %r15, %rbp        # i+1
        movq    %r13, %r12
        movq    %rsi, %rax2
        shlq    $3, %rax2
        subq    %rax2, %r12       # j-1
        movq    %r13, %rax3
        addq    %rax2, %rax3      # j+1
        movq    %rax3, %r13

        # r14 = dest line (recompute cleanly)
        movq    %rcx, %r14
        movq    %r8, %rax
        imulq   %rsi, %rax
        addq    %r9, %rax
        imulq   %rsi, %rax
        shlq    $3, %rax
        addq    %rax, %r14

        # ---- vector part over k ----
        movq    $1, %r10
.Lk_vec:
        cmpq    %r11, %r10
        jge     .Lk_scalar

        # load centre c = A[i,j,k..k+3]
        vmovupd (%r13,%r10,8), %ymm0   # c

        # d_i = A[i+1] - 2c + A[i-1]
        vmovupd (%rbp,%r10,8), %ymm1   # A[i+1]
        vsubpd  %ymm0, %ymm1, %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1    # A[i+1] - 2c
        vaddpd  (%rbx,%r10,8), %ymm1, %ymm1

        # d_j = A[i,j+1] - 2c + A[i,j-1]
        vmovupd (%r13,%r10,8), %ymm2    # j+1 is at offset +8*n
        vmovupd 8(%r13,%r10,8), %ymm2   # j+1
        vsubpd  %ymm0, %ymm2, %ymm2
        vsubpd  %ymm0, %ymm2, %ymm2
        vmovupd (%r12,%r10,8), %ymm3    # j-1
        vaddpd  %ymm3, %ymm2, %ymm2

        # d_k = A[i,j,k+1] - 2c + A[i,j,k-1]
        vmovupd 8(%r13,%r10,8), %ymm3   # k+1
        vsubpd  %ymm0, %ymm3, %ymm3
        vsubpd  %ymm0, %ymm3, %ymm3
        vaddpd  -8(%r13,%r10,8), %ymm3, %ymm3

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
        movq    %rsi, %rax
        subq    $1, %rax
        cmpq    %rax, %r10
        jge     .Lnext_j

        # load c
        movsd   (%r13,%r10,8), %xmm0

        # d_i
        movsd   (%rbp,%r10,8), %xmm1
        subsd   %xmm0, %xmm1
        subsd   %xmm0, %xmm1
        addsd   (%rbx,%r10,8), %xmm1

        # d_j
        movsd   8(%r13,%r10,8), %xmm2   # j+1
        subsd   %xmm0, %xmm2
        subsd   %xmm0, %xmm2
        addsd   (%r12,%r10,8), %xmm2

        # d_k
        movsd   8(%r13,%r10,8), %xmm3   # k+1
        subsd   %xmm0, %xmm3
        subsd   %xmm0, %xmm3
        addsd   -8(%r13,%r10,8), %xmm3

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
