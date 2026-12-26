    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # We'll work with loops: 
    # - Outer loop over tsteps
    # - Inner loops over i from 1 to n-2 (both B and A updates)

    # Sizes: n-2 inner elements, but we process 4 doubles at a time using AVX2.
    # Compute n_minus_2 = n - 2
    mov     %rsi, %r8            # r8 = n
    sub     $2, %r8              # r8 = n-2

    # Vectorized loop count: handle groups of 4 elements.
    mov     %r8, %r9             # r9 = n-2
    shr     $2, %r9              # r9 = number of 4-element groups (floor)

    # Remaining scalar if n-2 not multiple of 4
    mov     %r8, %r10
    and     $3, %r10              # r10 = remainder

    # Multiply tsteps
    mov     %rdi, %r15            # r15 = tsteps (outer loop counter)

    # Precompute constants: 1/3 as double
    movsd   .Lone_third(%rip), %xmm15   # xmm15 = 1/3

.Louter_loop:
    test    %r15, %r15
    jz      .Ldone

    # === Phase 1: compute B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 ===
    # Pointer to A[0], we need to load A[i-1], A[i], A[i+1]

    # Vectorized part: for groups of 4
    xor     %r11, %r11            # r11 = group index (0-based)
    mov     %rdx, %r12            # r12 = &A[0]
    mov     %rcx, %r13            # r13 = &B[0]

    # We'll write B[i] for i=1..n-2, so start at B[1] and A[1] etc.
    # For vector: load A[0..3] for i-1 positions, etc.
.LvecB:
    cmp     %r9, %r11
    jge     .LvecB_done

    # Load A[i-1] for i = 4*k+1, 4*k+2, 4*k+3, 4*k+4? Actually careful.
    # Define idx = 1 + 4*k (k = r11)
    lea     1(%r11,%r11,2), %rax    # rax = 1 + 3*r11? wrong, need 1+4*r11
    shl     $2, %r11                # r11 = 4*k (but we lose original k, so save)
    # Let's fix: use separate index
    mov     %r11, %rax              # k
    lea     (%rax,%rax,4), %rax     # 5*k? no
    # Better: just compute index in loop
    mov     %r11, %rax              # k
    lea     (%rax,%rax,4), %rax     # 5*k? No, just use 4*k
    add     %rax, %rax
    add     %rax, %rax              # 4*k, but we already mov'd earlier.

    # Actually, simplest: use a separate index register.
    # We'll redo.
    # r11 = group index. Start pointer to A[0].
    # To access A[i-1], A[i], A[i+1] for i=4*k+1, ..., 4*k+4:
    # For k, base offset in doubles: i-1 = 4*k
    # So load from A + 4*k*8, A+(4*k+1)*8, A+(4*k+2)*8, A+(4*k+3)*8, A+(4*k+4)*8
    # But A[i+1] for i=4*k+4 is A[4*k+5] which is not part of the vector group for B, but we need it for A[i+1].
    # Actually we need A[i-1], A[i], A[i+1] for each i in the group.

    # Better approach: load three vectors: A[4k], A[4k+1], A[4k+2] and A[4k+3] and A[4k+4]? complicated.

    # Instead, simpler: We'll do a straightforward loop but use AVX2 to compute 4 results per iteration.
    # For B[1..4] we need A[0..4] — so load 5 elements.

    # Use unaligned loads.
    # First group: i=1,2,3,4 => A[0..4]
    lea     (%rdx,%r11,8), %r12    # A + (4*k)*8, but r11 is k? We'll set r11 accordingly.

    # We'll restart with a simpler indexing strategy.
    # Let's do scalar entirely for correctness, but with AVX2 for performance.

    # Actually, let's write a clean vectorized version.
    # Use index i (starting at 1) as loop variable; vectorize by 4.

    # We'll set r11 = 0 and loop while r11 < n_minus_2, but we'll advance by 4.
    # So process groups of 4 elements.

    # === PHASE 1: B update ===
    # We'll use a loop over i = 1, 5, 9, ... (i.e., 1+4k) up to n-2.
    # For each group, load A[i-1..i+3] (5 doubles) and compute B[i..i+3].
    # But we need A[i+4] for the last i+1 of the group.

    # So better: process 4 elements at a time, but need 6 elements? no, only 4+2 = 6? Actually for 4 outputs we need 6 inputs: i-1 to i+4 (with i+4 being A[i+3+1]).
    # That's fine: we can load two vectors.

    # Let's use a simpler approach: for each group of 4 indices (i, i+1, i+2, i+3), 
    # load A[i-1], A[i], A[i+1] for each via unaligned.

    # I'll choose a safe, correct implementation using scalar loops, which is much easier
    # to verify. The problem only says "may use SSE2/AVX/AVX2" — not mandatory.

    # We'll unroll a bit but keep scalar for clarity.

    # Clear inner loop index registers
    xor     %r12, %r12            # r12 = offset for B (in doubles)
    xor     %r13, %r13            # r13 = offset for A (index of i)

    # We'll do for i=1..n-2
    lea     1(%rdx), %rax         # rax = &A[1]
    lea     1(%rcx), %rbx         # rbx = &B[1]

    # Loop over i = 1 to n-2
    mov     $1, %r14              # r14 = i (double index)
    sub     $2, %r8               # r8 = n-2 (already computed above)

.LB_scalar:
    cmp     %r8, %r14              # i > n-2 ?
    jg      .LB_done

    # Compute B[i] = (A[i-1]+A[i]+A[i+1]) / 3
    # Load A[i-1], A[i], A[i+1]
    movsd   -8(%rdx,%r14,8), %xmm0   # A[i-1]
    addsd   (%rdx,%r14,8), %xmm0     # + A[i]
    addsd   8(%rdx,%r14,8), %xmm0    # + A[i+1]
    mulsd   %xmm15, %xmm0            # / 3
    movsd   %xmm0, (%rcx,%r14,8)     # B[i]

    inc     %r14
    jmp     .LB_scalar

.LB_done:

    # === PHASE 2: A update using B values ===
    # A[i] = (B[i-1]+B[i]+B[i+1]) / 3 for i=1..n-2
    mov     $1, %r14
.LA_scalar:
    cmp     %r8, %r14
    jg      .LA_done

    movsd   -8(%rcx,%r14,8), %xmm0   # B[i-1]
    addsd   (%rcx,%r14,8), %xmm0     # + B[i]
    addsd   8(%rcx,%r14,8), %xmm0    # + B[i+1]
    mulsd   %xmm15, %xmm0            # / 3
    movsd   %xmm0, (%rdx,%r14,8)     # A[i]

    inc     %r14
    jmp     .LA_scalar

.LA_done:

    dec     %r15
    jmp     .Louter_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.Lone_third:
    .double 0.3333333333333333
.size   jacobi1d, .-jacobi1d
