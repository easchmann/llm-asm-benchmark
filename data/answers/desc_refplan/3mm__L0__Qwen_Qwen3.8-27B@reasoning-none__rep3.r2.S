.text
.globl mm3

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
#        stack: +8=A, +16=B, +24=F, +32=C, +40=D, +48=G

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 6 pushes (48 bytes):
    # stack: +56=A, +64=B, +72=F, +80=C, +88=D, +96=G
    # Save sizes to avoid clobbering
    movq    %rdi, 104(%rsp)   # ni
    movq    %rsi, 112(%rsp)   # nj
    movq    %rdx, 120(%rsp)   # nk
    movq    %rcx, 128(%rsp)   # nl
    movq    %r8,  136(%rsp)   # nm

    # Load matrix pointers
    movq    56(%rsp), %r10    # A
    movq    64(%rsp), %r11    # B
    movq    72(%rsp), %r12    # F
    movq    80(%rsp), %r13    # C
    movq    88(%rsp), %r14    # D
    movq    96(%rsp), %r15    # G

    # ---- Part 1: E = A * B ----
    # E (r9) is ni x nj, A (r10) is ni x nk, B (r11) is nk x nj
    movq    112(%rsp), %r16   # r16 = nj
    movq    120(%rsp), %r17   # r17 = nk
    movq    %r16, %r10
    andq    $-4, %r10         # r10 = nj & ~3

    xorq    %rbx, %rbx        # i = 0
    movq    104(%rsp), %rax
    testq   %rax, %rax
    je      .Lp1_done

.Lp1_i_loop:
    # Compute E[i] pointer
    movq    %r16, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%r9,%rax), %r13  # r13 = E[i]

    # Compute A[i] pointer
    movq    %r17, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%r10,%rax), %r14 # r14 = A[i]

    # Zero E[i]: nj elements
    movq    %r10, %rax
    sarq    $2, %rax          # rax = (nj&~3)/4
    testq   %rax, %rax
    jz      .Lp1_zero_tail
    xorq    %rcx, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
.Lp1_zero_vec:
    vmovupd %ymm0, (%r13,%rcx)
    addq    $32, %rcx
    decq    %rax
    jnz     .Lp1_zero_vec

.Lp1_zero_tail:
    movq    %r16, %rax
    subq    %r10, %rax
    testq   %rax, %rax
    jz      .Lp1_zero_done
    leaq    (%r13,%r10,8), %rcx
    vxorpd  %xmm0, %xmm0, %xmm0
.Lp1_zero_tail_loop:
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Lp1_zero_tail_loop

.Lp1_zero_done:
    # k loop
    xorq    %rbp, %rbp
    testq   %r17, %r17
    je      .Lp1_next_i

.Lp1_k_loop:
    # val = A[i][k]
    movsd   0(%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # B[k] pointer
    movq    %r16, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    leaq    (%r11,%rax), %r15

    # Vector part
    movq    %r10, %rax
    sarq    $2, %rax
    testq   %rax, %rax
    jz      .Lp1_k_tail
    xorq    %rcx, %rcx
.Lp1_k_vec:
    vmovupd (%r15,%rcx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rcx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rcx)
    addq    $32, %rcx
    decq    %rax
    jnz     .Lp1_k_vec

.Lp1_k_tail:
    movq    %r16, %rax
    subq    %r10, %rax
    testq   %rax, %rax
    jz      .Lp1_k_next
    leaq    (%r13,%r10,8), %rcx
    leaq    (%r15,%r10,8), %r8
    movsd   0(%r14,%rbp,8), %xmm1
.Lp1_k_tail_loop:
    mulsd   (%r8), %xmm1
    movsd   0(%rcx), %xmm2
    addsd   %xmm1, %xmm2
    vmovsd  %xmm2, 0(%rcx)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rax
    jnz     .Lp1_k_tail_loop

.Lp1_k_next:
    addq    $1, %rbp
    cmpq    %r17, %rbp
    jl      .Lp1_k_loop

.Lp1_next_i:
    addq    $1, %rbx
    cmpq    104(%rsp), %rbx
    jl      .Lp1_i_loop

.Lp1_done:
    # ---- Part 2: F = C * D ----
    movq    128(%rsp), %r16   # r16 = nl
    movq    136(%rsp), %r17   # r17 = nm
    movq    %r16, %r10
    andq    $-4, %r10         # r10 = nl & ~3

    xorq    %rbx, %rbx
    movq    112(%rsp), %rax
    testq   %rax, %rax
    je      .Lp2_done

.Lp2_i_loop:
    # F[i] pointer
    movq    %r16, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    72(%rsp), %rcx
    leaq    (%rcx,%rax), %r15  # r15 = F[i]

    # C[i] pointer
    movq    %r17, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    80(%rsp), %rcx
    leaq    (%rcx,%rax), %r13  # r13 = C[i]

    # Zero F[i]
    movq    %r10, %rax
    sarq    $2, %rax
    testq   %rax, %rax
    jz      .Lp2_zero_tail
    xorq    %rcx, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
.Lp2_zero_vec:
    vmovupd %ymm0, (%r15,%rcx)
    addq    $32, %rcx
    decq    %rax
    jnz     .Lp2_zero_vec

.Lp2_zero_tail:
    movq    %r16, %rax
    subq    %r10, %rax
    testq   %rax, %rax
    jz      .Lp2_zero_done
    leaq    (%r15,%r10,8), %rcx
    vxorpd  %xmm0, %xmm0, %xmm0
.Lp2_zero_tail_loop:
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Lp2_zero_tail_loop

.Lp2_zero_done:
    # k loop
    xorq    %rbp, %rbp
    testq   %r17, %r17
    je      .Lp2_next_i

.Lp2_k_loop:
    # val = C[i][k]
    movsd   0(%r13,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # D[k] pointer
    movq    %r16, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    leaq    88(%rsp), %rcx
    leaq    (%rcx,%rax), %rcx  # rcx = D[k]

    # Vector part
    movq    %r10, %rax
    sarq    $2, %rax
    testq   %rax, %rax
    jz      .Lp2_k_tail
    xorq    %r8, %r8
.Lp2_k_vec:
    vmovupd (%rcx,%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r15,%r8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%r8)
    addq    $32, %r8
    decq    %rax
    jnz     .Lp2_k_vec

.Lp2_k_tail:
    movq    %r16, %rax
    subq    %r10, %rax
    testq   %rax, %rax
    jz      .Lp2_k_next
    leaq    (%r15,%r10,8), %r8
    leaq    (%rcx,%r10,8), %r11
    movsd   0(%r13,%rbp,8), %xmm1
.Lp2_k_tail_loop:
    mulsd   (%r11), %xmm1
    movsd   0(%r8), %xmm2
    addsd   %xmm1, %xmm2
    vmovsd  %xmm2, 0(%r8)
    addq    $8, %r8
    addq    $8, %r11
    decq    %rax
    jnz     .Lp2_k_tail_loop

.Lp2_k_next:
    addq    $1, %rbp
    cmpq    %r17, %rbp
    jl      .Lp2_k_loop

.Lp2_next_i:
    addq    $1, %rbx
    cmpq    112(%rsp), %rbx
    jl      .Lp2_i_loop

.Lp2_done:
    # ---- Part 3: G = E * F ----
    movq    128(%rsp), %r16   # r16 = nl
    movq    %r16, %r10
    andq    $-4, %r10         # r10 = nl & ~3
    movq    96(%rsp), %r15    # r15 = G base
    movq    72(%rsp), %r12    # r12 = F base
    movq    112(%rsp), %r17   # r17 = nj (inner dim)

    xorq    %rbx, %rbx
    movq    104(%rsp), %rax
    testq   %rax, %rax
    je      .Lp3_done

.Lp3_i_loop:
    # G[i] pointer
    movq    %r16, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%r15,%rax), %r13  # r13 = G[i]

    # E[i] pointer
    movq    112(%rsp), %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%r9,%rax), %r14   # r14 = E[i]

    # Zero G[i]
    movq    %r10, %rax
    sarq    $2, %rax
    testq   %rax, %rax
    jz      .Lp3_zero_tail
    xorq    %rcx, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
.Lp3_zero_vec:
    vmovupd %ymm0, (%r13,%rcx)
    addq    $32, %rcx
    decq    %rax
    jnz     .Lp3_zero_vec

.Lp3_zero_tail:
    movq    %r16, %rax
    subq    %r10, %rax
    testq   %rax, %rax
    jz      .Lp3_zero_done
    leaq    (%r13,%r10,8), %rcx
    vxorpd  %xmm0, %xmm0, %xmm0
.Lp3_zero_tail_loop:
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Lp3_zero_tail_loop

.Lp3_zero_done:
    # k loop
    xorq    %rbp, %rbp
    testq   %r17, %r17
    je      .Lp3_next_i

.Lp3_k_loop:
    # val = E[i][k]
    movsd   0(%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # F[k] pointer
    movq    %r16, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rcx  # rcx = F[k]

    # Vector part
    movq    %r10, %rax
    sarq    $2, %rax
    testq   %rax, %rax
    jz      .Lp3_k_tail
    xorq    %r8, %r8
.Lp3_k_vec:
    vmovupd (%rcx,%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%r8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%r8)
    addq    $32, %r8
    decq    %rax
    jnz     .Lp3_k_vec

.Lp3_k_tail:
    movq    %r16, %rax
    subq    %r10, %rax
    testq   %rax, %rax
    jz      .Lp3_k_next
    leaq    (%r13,%r10,8), %r8
    leaq    (%rcx,%r10,8), %r11
    movsd   0(%r14,%rbp,8), %xmm1
.Lp3_k_tail_loop:
    mulsd   (%r11), %xmm1
    movsd   0(%r8), %xmm2
    addsd   %xmm1, %xmm2
    vmovsd  %xmm2, 0(%r8)
    addq    $8, %r8
    addq    $8, %r11
    decq    %rax
    jnz     .Lp3_k_tail_loop

.Lp3_k_next:
    addq    $1, %rbp
    cmpq    %r17, %rbp
    jl      .Lp3_k_loop

.Lp3_next_i:
    addq    $1, %rbx
    cmpq    104(%rsp), %rbx
    jl      .Lp3_i_loop

.Lp3_done:
    vzeroupper
    addq    $48, %rsp
    ret
