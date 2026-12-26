        .text
        .globl  heat3d
heat3d:
        # rdi = tsteps, rsi = n, rdx = A, rcx = B

        # Preserve callee-saved registers
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # Save arguments
        mov     %rdi, %r15          # tsteps
        mov     %rsi, %r14          # n
        mov     %rdx, %r13          # A
        mov     %rcx, %r12          # B

        # n, n-2, n-1 useful constants
        mov     %r14, %rax
        sub     $2, %rax            # n-2 (interior limit)
        mov     %rax, %rbp          # keep n-2 in rbp

        # For loops: i = 1 to n-2, j = 1 to n-2, k = 1 to n-2
        # We use SSE/AVX for the inner k loop with possible remainder.

        # First big time loop.
        # We'll work on each (i,j) row.

        # Constants we need:
        # 0.125, 0.25 (for -0.25 center) -> will use scalar math then add.

        movsd   .Ldouble_one(%rip), %xmm15   # 1.0
        movsd   .Ldouble_pt125(%rip), %xmm14 # 0.125

        # Outer time loop
.Ltime_loop:
        # t = 0 .. tsteps-1

        # -------------------------
        # FIRST PASS: A -> B
        # -------------------------

        # i loop: 1..n-2
        mov     $1, %rbx                # i = 1
.Li_loop_AtoB:
        cmp     %rbp, %rbx
        jge     .Lend_i_loop_AtoB

        # j loop: 1..n-2
        mov     $1, %r9                 # j = 1
.Lj_loop_AtoB:
        cmp     %rbp, %r9
        jge     .Lend_j_loop_AtoB

        # Compute base offset for (i,j) in both A and B.
        # Index = ((i*n)+j)*n + k ; k handled in inner loop.

        mov     %rbx, %rax
        imul    %r14, %rax              # i*n
        add     %r9, %rax               # + j
        imul    %r14, %rax              # * n  -> base offset for k=0
        lea     (%r13,%rax,8), %r10     # A_ptr = A + base*8
        lea     (%r12,%rax,8), %r11     # B_ptr = B + base*8

        # k loop: 1..n-2, process 4 doubles at a time with AVX2
        mov     $1, %rcx                # k = 1
        # Compute n-2 (interior limit) and use remainder handling.
        mov     %rbp, %rdx              # n-2
        sub     $1, %rdx                # max k index to process = n-3 (since start at 1)
        # Actually: we loop k from 1 to (n-3) inclusive in full steps of 4.

        # Determine loop trip count for vectorized part:
        # vector_len = (n-2 - 1) / 4  (integer division)
        mov     %rbp, %rax
        sub     $1, %rax                # n-3
        shr     $2, %rax                # floor((n-3)/4) -> number of 4-elem groups

        # loop vectorized:
        xor     %r8, %r8                # vector index counter
.Lk_loop_vec_AtoB:
        cmp     %rax, %r8
        jge     .Lend_k_loop_vec_AtoB

        # compute addresses for this k group: k = 1 + r8*4
        lea     (%r10,%rcx,8), %rsi     # ptr A in
        lea     (%r11,%rcx,8), %rdi     # ptr B out

        # Load A[i+1][j][k..k+3]
        mov     %rbx, %rax
        add     $1, %rax
        imul    %r14, %rax
        add     %r9, %rax
        imul    %r14, %rax
        lea     (%r13,%rax,8), %rdx
        vmovupd (%rdx,%rcx,8), %ymm0   # A[i+1]
        # A[i-1]
        mov     %rbx, %rax
        sub     $1, %rax
        imul    %r14, %rax
        add     %r9, %rax
        imul    %r14, %rax
        lea     (%r13,%rax,8), %rdx
        vmovupd (%rdx,%rcx,8), %ymm1   # A[i-1]

        vaddpd  %ymm1, %ymm0, %ymm0    # A[i+1] + A[i-1]

        # A[i][j][k..k+3] plus the center weight contribution
        vmovupd (%rsi), %ymm2          # A[i][j][k]
        vaddpd  %ymm2, %ymm0, %ymm0    # + A[i][j][k] for later

        # A[i][j+1][k..k+3]
        mov     %rbx, %rax
        imul    %r14, %rax
        add     %r9, %rax
        add     $1, %rax
        imul    %r14, %rax
        lea     (%r13,%rax,8), %rdx
        vmovupd (%rdx,%rcx,8), %ymm3   # A[i][j+1]
        vaddpd  %ymm3, %ymm0, %ymm0    # add that

        # A[i][j-1]
        mov     %rbx, %rax
        imul    %r14, %rax
        add     %r9, %rax
        sub     $1, %rax
        imul    %r14, %rax
        lea     (%r13,%rax,8), %rdx
        vmovupd (%rdx,%rcx,8), %ymm4   # A[i][j-1]
        vaddpd  %ymm4, %ymm0, %ymm0

        # A[i][j][k+1..k+4] but careful: need A[i][j][k-1] and A[i][j][k+1]
        lea     -8(%rsi), %rdx
        vmovupd (%rdx), %ymm5          # A[i][j][k-1]
        lea     8(%rsi), %rdx
        vmovupd (%rdx), %ymm6          # A[i][j][k+1]
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm0, %ymm0

        # Need to subtract 2*center (three times) => subtract 6*center total?
        # Note formula: 
        # 0.125*( (Ap1+Am1) - 2*c ) + 0.125*( (Ajp1+AJm1) - 2*c ) + 0.125*( (Akp1+Akm1) - 2*c ) + c
        # = 0.125*(Ap1+Am1+Ajp1+AJm1+Akp1+Akm1 - 6*c) + c
        vmulpd  %ymm2, %ymm7, %ymm7     # we need 6*c preparation
        # But we haven't set ymm7
        # Better: We'll compute as:

        # We have sum as in ymm0 = all six neighbors
        # We want: 0.125*(sum - 6*c) + c
        vmovapd %ymm2, %ymm7
        vaddpd  %ymm2, %ymm7, %ymm7    # 2c
        vaddpd  %ymm2, %ymm7, %ymm7    # 3c
        vaddpd  %ymm2, %ymm7, %ymm7    # 4c
        vaddpd  %ymm2, %ymm7, %ymm7    # 5c
        vaddpd  %ymm2, %ymm7, %ymm7    # 6c

        vsubpd  %ymm7, %ymm0, %ymm0    # sum - 6c
        vmulpd  %ymm14, %ymm0, %ymm0   # 0.125 * (sum - 6c)
        vaddpd  %ymm2, %ymm0, %ymm0    # + c

        # Store to B
        vmovupd %ymm0, (%rdi)

        # advance k counter and index
        add     $4, %rcx
        inc     %r8
        jmp     .Lk_loop_vec_AtoB

.Lend_k_loop_vec_AtoB:

        # Handle remainder (if any) for k = 1..n-3, but up to n-2
        # Let's loop from k = 1 to n-2 for scalar part, but skip those already handled.
        # We already did k=1 .. 1+vec_count*4 -1
        lea     1(%rcx), %rdx           # ensure we start at correct remainder k

        # But easier: just do scalar from 1 to n-2 always and skip vector part in code? No, we have vector part above.

        # We'll finish with scalar loop from k=1 to n-2 (will re-do vec part also few if vec_count=0, but that's okay, we can simplify).
        # For simplicity, we'll just do full scalar remainder:
        mov     $1, %rcx                # k=1
.Lk_loop_scalar_AtoB:
        cmp     %rbp, %rcx
        jge     .Lend_k_loop_scalar_AtoB

        # Compute scalar value (only one element) - reuse code from vector part but scalar
        # We'll just inline:

        # A[i+1][j][k]
        mov     %rbx, %rax
        add     $1, %rax
        imul    %r14, %rax
        add     %r9, %rax
        imul    %r14, %rax
        lea     (%r13,%rax,8), %rdx
        movsd   (%rdx,%rcx,8), %xmm0   # tmp = A[i+1][j][k]

        # A[i-1][j][k]
        mov     %rbx, %rax
        sub     $1, %rax
        imul    %r14, %rax
        add     %r9, %rax
        imul    %r14, %rax
        lea     (%r13,%rax,8), %rdx
        addsd   (%rdx,%rcx,8), %xmm0

        # A[i][j][k]
        lea     (%r10,%rcx,8), %rsi
        movsd   (%rsi), %xmm2
        addsd   %xmm2, %xmm0

        # A[i][j+1][k]
        mov     %rbx, %rax
        imul    %r14, %rax
        add     %r9, %rax
        add     $1, %rax
        imul    %r14, %rax
        lea     (%r13,%rax,8), %rdx
        addsd   (%rdx,%rcx,8), %xmm0

        # A[i][j-1][k]
        mov     %rbx, %rax
        imul    %r14, %rax
        add     %r9, %rax
        sub     $1, %rax
        imul    %r14, %rax
        lea     (%r13,%rax,8), %rdx
        addsd   (%rdx,%rcx,8), %xmm0

        # A[i][j][k-1]
        lea     -8(%rsi), %rdx
        addsd   (%rdx), %xmm0

        # A[i][j][k+1]
        lea     8(%rsi), %rdx
        addsd   (%rdx), %xmm0

        # now subtract 6*c
        movapd  %xmm2, %xmm1
        addpd   %xmm2, %xmm1   # 2c
        addpd   %xmm2, %xmm1   # 3c
        addpd   %xmm2, %xmm1   # 4c
        addpd   %xmm2, %xmm1   # 5c
        addpd   %xmm2, %xmm1   # 6c
        subpd   %xmm1, %xmm0
        mulsd   %xmm14, %xmm0
        addsd   %xmm2, %xmm0

        # store to B
        lea     (%r11,%rcx,8), %rdi
        movsd   %xmm0, (%rdi)

        inc     %rcx
        jmp     .Lk_loop_scalar_AtoB

.Lend_k_loop_scalar_AtoB:

        inc     %r9
        jmp     .Lj_loop_AtoB

.Lend_j_loop_AtoB:

        inc     %rbx
        jmp     .Li_loop_AtoB

.Lend_i_loop_AtoB:

        # -------------------------
        # SECOND PASS: B -> A
        # -------------------------

        # i loop: 1..n-2
        mov     $1, %rbx
.Li_loop_BtoA:
        cmp     %rbp, %rbx
        jge     .Lend_i_loop_BtoA

        # j loop: 1..n-2
        mov     $1, %r9
.Lj_loop_BtoA:
        cmp     %rbp, %r9
        jge     .Lend_j_loop_BtoA

        mov     %rbx, %rax
        imul    %r14, %rax
        add     %r9, %rax
        imul    %r14, %rax
        lea     (%r12,%rax,8), %r10     # B_ptr
        lea     (%r13,%rax,8), %r11     # A_ptr

        # scalar loop for simplicity (we could vectorize but this is okay)
        mov     $1, %rcx
.Lk_loop_scalar_BtoA:
        cmp     %rbp, %rcx
        jge     .Lend_k_loop_scalar_BtoA

        # B[i+1][j][k]
        mov     %rbx, %rax
        add     $1, %rax
        imul    %r14, %rax
        add     %r9, %rax
        imul    %r14, %rax
        lea     (%r12,%rax,8), %rdx
        movsd   (%rdx,%rcx,8), %xmm0

        # B[i-1][j][k]
        mov     %rbx, %rax
        sub     $1, %rax
        imul    %r14, %rax
        add     %r9, %rax
        imul    %r14, %rax
        lea     (%r12,%rax,8), %rdx
        addsd   (%rdx,%rcx,8), %xmm0

        # B[i][j][k]
        lea     (%r10,%rcx,8), %rsi
        movsd   (%rsi), %xmm2
        addsd   %xmm2, %xmm0

        # B[i][j+1][k]
        mov     %rbx, %rax
        imul    %r14, %rax
        add     %r9, %rax
        add     $1, %rax
        imul    %r14, %rax
        lea     (%r12,%rax,8), %rdx
        addsd   (%rdx,%rcx,8), %xmm0

        # B[i][j-1][k]
        mov     %rbx, %rax
        imul    %r14, %rax
        add     %r9, %rax
        sub     $1, %rax
        imul    %r14, %rax
        lea     (%r12,%rax,8), %rdx
        addsd   (%rdx,%rcx,8), %xmm0

        # B[i][j][k-1]
        lea     -8(%rsi), %rdx
        addsd   (%rdx), %xmm0

        # B[i][j][k+1]
        lea     8(%rsi), %rdx
        addsd   (%rdx), %xmm0

        # subtract 6*c
        movapd  %xmm2, %xmm1
        addpd   %xmm2, %xmm1
        addpd   %xmm2, %xmm1
        addpd   %xmm2, %xmm1
        addpd   %xmm2, %xmm1
        addpd   %xmm2, %xmm1
        subpd   %xmm1, %xmm0
        mulsd   %xmm14, %xmm0
        addsd   %xmm2, %xmm0

        lea     (%r11,%rcx,8), %rdi
        movsd   %xmm0, (%rdi)

        inc     %rcx
        jmp     .Lk_loop_scalar_BtoA

.Lend_k_loop_scalar_BtoA:

        inc     %r9
        jmp     .Lj_loop_BtoA

.Lend_j_loop_BtoA:

        inc     %rbx
        jmp     .Li_loop_BtoA

.Lend_i_loop_BtoA:

        # decrement tsteps loop counter
        dec     %r15
        jnz     .Ltime_loop

        # restore registers
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .section .rodata
.Ldouble_one:
        .double 1.0
.Ldouble_pt125:
        .double 0.125
