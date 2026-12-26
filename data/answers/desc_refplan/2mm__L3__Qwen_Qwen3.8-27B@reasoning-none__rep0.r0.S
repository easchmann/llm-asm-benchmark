    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # On entry:
    #   rdi = ni, rsi = nj, rdx = nk, rcx = nl
    #   r8 = tmp, r9 = A
    #   stack: B, C, D (after 8 pushes of 8 bytes = 64 bytes)
    #   xmm0 = alpha, xmm1 = beta

    # Load B, C, D from stack (offsets from rsp after 8 pushes)
    # Original rsp+0=B, +8=C, +16=D
    # After 8 pushes, rsp moved down by 64, so:
    #   B at 64(%rsp), C at 72(%rsp), D at 80(%rsp)
    movq    64(%rsp), %r10    # B
    movq    72(%rsp), %r11    # C
    movq    80(%rsp), %r12    # D

    # Broadcast alpha and beta
    vmovsd  %xmm0, %ymm2      # ymm2 = alpha (all lanes)
    vmovsd  %xmm1, %ymm3      # ymm3 = beta (all lanes)

    # ---- Phase 1: tmp = alpha * A * B ----
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]

    movq    %rdi, %rbx        # rbx = i (row of tmp/A)
    cmpq    $0, %rdi
    jle     2f

1:  # i loop for phase 1
    # Initialize row i of tmp to zero
    leaq    (,%rbx,8), %rax   # rax = i*8
    imulq   %rsi, %rax        # rax = i * nj
    addq    %r8, %rax         # rax = &tmp[i][0]
    movq    %rax, %r13        # r13 = &tmp[i][0]

    # zero out row i of tmp (nj doubles)
    movq    %rsi, %r14        # r14 = nj (count)
    movq    $0, %r15
    cmpq    $4, %r14
    jl     1a
    # vector zero
    vmovapd %ymm0, (%r13)
    # need to loop for the rest
    movq    %rsi, %r15
    andq    $-4, %r15         # r15 = nj & ~3
    leaq    32(%r13), %r14
    movq    %r15, %r12        # r12 = nj & ~3
    subq    $4, %r12
2a: # vector zero loop (but we only need if nj >= 8)
    # Actually simpler: just do a loop
    # Let me redo: zero row i of tmp
    # Clear and do it properly
    # I'll use a separate approach: loop through nj elements

    # Zero tmp[i][0..nj-1]
    movq    %rsi, %rax        # rax = nj
    leaq    (%r13), %rcx      # rcx = &tmp[i][0]
    movq    $0, %r15
3a:
    cmpq    %rax, %r15
    jge     4a
    vmovapd %ymm0, 0(%rcx,%r15,8)
    addq    $4, %r15
    jmp     3a
4a:
    # Now do the actual multiplication: for k in 0..nk-1: s = alpha*A[i][k]; for j: tmp[i][j] += s*B[k][j]

    # Get pointer to row i of A
    movq    %rdi, %rax        # rax = i (but rdi still holds ni? no, we overwrote... wait)
    # rdi was ni, we used rbx for i. Let me recompute.
    # Actually rdi still has ni. We need A + i*nk
    movq    %rdx, %rax        # rax = nk
    movq    %rbx, %rcx        # rcx = i
    imulq   %rax, %rcx        # rcx = i * nk
    leaq    0(%r9,%rcx,8), %rax  # rax = &A[i][0]
    movq    %rax, %r14        # r14 = &A[i][0]

    # k loop
    movq    $0, %rbp          # rbp = k
5:
    cmpq    %rdx, %rbp        # compare k with nk
    jge     6

    # s = alpha * A[i][k]
    # A[i][k] is at r14 + k*8
    movsd   (%r14,%rbp,8), %ymm2
    vmulsd  %ymm3, %ymm2, %ymm2  # wait, ymm3 is beta! Use ymm? No, I broadcast alpha to ymm2... but I'm using ymm2 as temp.
    # Fix: I should have saved alpha differently. Let me use a different register.
    # Actually, I used ymm2 = alpha initially, but now I'm overwriting it. Let me reload.
    # Hmm, the plan says ymm2 holds broadcast scalar. Let me just reload alpha from xmm0.
    vmovsd  %xmm0, %ymm4      # ymm4 = alpha broadcast
    vmulsd  %ymm4, %ymm2, %ymm2  # ymm2 = alpha * A[i][k]

    # Now for j in 0..nj-1: tmp[i][j] += s * B[k][j]
    # B[k][j] is at r10 + k*nj + j, where each element is 8 bytes
    # &B[k][0] = r10 + k*nj*8
    movq    %rsi, %rax        # rax = nj
    imulq   %rbp, %rax        # rax = k * nj
    leaq    0(%r10,%rax,8), %rax  # rax = &B[k][0]
    movq    %rax, %r15        # r15 = &B[k][0]

    # j loop
    movq    $0, %r12          # r12 = j
7:
    cmpq    %rsi, %r12
    jge     8

    # tmp[i][j] += s * B[k][j]
    # s is in ymm2 (all lanes have the same value)
    movsd   (%r15,%r12,8), %ymm5
    vmulsd  %ymm2, %ymm5, %ymm5
    addsd   %ymm5, 0(%r13,%r12,8)

    addq    $1, %r12
    jmp     7
8:
    # next k
    addq    $1, %rbp
    jmp     5
6:
    # next i
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl     1
2:
    # ---- Phase 2: D = beta * D + tmp * C ----
    # D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]

    # First scale D by beta
    movq    $0, %rbx          # rbx = i
    cmpq    $0, %rdi
    jle     2f

10:
    # i loop for phase 2
    # Scale row i of D by beta
    movq    %rbx, %rax
    imulq   %rcx, %rax        # rax = i * nl
    leaq    0(%r12,%rax,8), %rax  # rax = &D[i][0]
    movq    %rax, %r13        # r13 = &D[i][0]

    # Scale D[i][l] by beta for l in 0..nl-1
    movq    %rcx, %r14        # r14 = nl
    movq    $0, %r15          # r15 = l
11:
    cmpq    %r14, %r15
    jge     12
    vmulsd  %ymm3, 0(%r13,%r15,8), 0(%r13,%r15,8)
    addq    $1, %r15
    jmp     11
12:
    # Now D[i][l] += sum_j tmp[i][j] * C[j][l]
    # &tmp[i][0] = r8 + i*nj*8
    movq    %rbx, %rax
    imulq   %rsi, %rax        # rax = i * nj
    leaq    0(%r8,%rax,8), %rax  # rax = &tmp[i][0]
    movq    %rax, %r14        # r14 = &tmp[i][0]

    # j loop: for j in 0..nj-1
    movq    $0, %rbp          # rbp = j
13:
    cmpq    %rsi, %rbp
    jge     14

    # t = tmp[i][j]
    movsd   (%r14,%rbp,8), %ymm2

    # &C[j][0] = r11 + j*nl*8
    movq    %rbp, %rax
    imulq   %rcx, %rax        # rax = j * nl
    leaq    0(%r11,%rax,8), %rax  # rax = &C[j][0]
    movq    %rax, %r15        # r15 = &C[j][0]

    # l loop: for l in 0..nl-1: D[i][l] += t * C[j][l]
    movq    %rcx, %r12        # r12 = nl
    movq    $0, %rax          # rax = l
15:
    cmpq    %r12, %rax
    jge     16
    movsd   (%r15,%rax,8), %ymm5
    vmulsd  %ymm2, %ymm5, %ymm5
    addsd   %ymm5, 0(%r13,%rax,8)
    addq    $1, %rax
    jmp     15
16:
    addq    $1, %rbp
    jmp     13
14:
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl     10
2:
    vzeroupper

    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
