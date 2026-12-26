.text
.globl mm2
.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V x86-64 calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = alpha
#   %r9  = beta
#   stack: tmp, A, B, C, D
#
# Memory layout (row-major):
#   A: ni x nk, stride nk
#   B: nk x nj, stride nj
#   C: nj x nl, stride nl
#   D: ni x nl, stride nl
#   tmp: ni x nj, stride nj
#
# Computation:
#   Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
#   Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Prologue for local variables
    subq    $16, %rsp   # align stack and reserve some space

    # Load arguments from stack
    # After pushq *6, rsp points to the return address.
    # Arguments are at [rsp+8*6+8 + offset]
    # Let's compute: after 6 pushes, rsp has moved down by 48 bytes.
    # Original stack pointer (at function entry) = rsp + 48
    # Arguments are at:
    #   tmp: [rsp+48+8] = [rsp+56]
    #   A:   [rsp+48+16] = [rsp+64]
    #   B:   [rsp+48+24] = [rsp+72]
    #   C:   [rsp+48+32] = [rsp+80]
    #   D:   [rsp+48+40] = [rsp+88]
    movq    56(%rsp), %r10   # tmp
    movq    64(%rsp), %r11   # A
    movq    72(%rsp), %r12   # B
    movq    80(%rsp), %r13   # C
    movq    88(%rsp), %r14   # D

    # Register assignments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = alpha
    # %r9  = beta
    # %r10 = tmp
    # %r11 = A
    # %r12 = B
    # %r13 = C
    # %r14 = D
    # %r15 = unused, we'll use for indexing
    # %rbx, %r12, %r13, %r14, %r15 were saved

    # We'll use xmm/ymm registers for computation.
    # SSE2 is available, so we can use xmm0-xmm15.
    # Let's use simple scalar approach for clarity, though it won't be fast.
    # Actually, let's use a straightforward triple-nested loop with scalar arithmetic.

    # Phase 1: Compute tmp = alpha * (A * B)
    # for i in 0..ni-1
    #   for j in 0..nj-1
    #     sum = 0
    #     for k in 0..nk-1
    #       sum += A[i][k] * B[k][j]
    #     tmp[i][j] = alpha * sum

    # We'll use these registers for loop indices:
    # %rax = i
    # %rbx = j (saved, but we can reuse since we're done with it)
    # %r15 = k
    # %rdi = ni, %rsi = nj, %rdx = nk

    # Let me reorganize: we saved %rbx, so we can use it for j.
    # Actually, let's use:
    # %rax = i
    # %rbx = j
    # %r15 = k
    # We have ni in %rdi, nj in %rsi, nk in %rdx, nl in %rcx

    # We'll use xmm registers for accumulation.
    # Let's do scalar double precision operations.

    xorq    %rax, %rax          # i = 0

.Louter_i_1:
    # i = %rax
    # Check if i < ni
    cmpq    %rdi, %rax
    jge     .Ldone_phase1

    # A_i_row_start = A + i * nk * 8
    movq    %rdx, %r15
    imulq   %r15, %rax          # i * nk -> %rax
    movq    %r15, %r15
    # Actually, let's be more careful:
    # A_i = A + i * nk * 8
    movq    %rdx, %r15
    imulq   %rax, %r15          # r15 = i * nk
    movq    %r11, %rax
    salq    $3, %r15
    addq    %r15, %rax          # rax = A_i pointer

    xorq    %rbx, %rbx          # j = 0

.Linner_j_1:
    # j = %rbx
    cmpq    %rsi, %rbx
    jge     .Lnext_i_1

    # Compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # B_kj = B + (k * nj + j)
    # We need to accumulate sum = 0
    xorpd   %xmm0, %xmm0        # sum = 0

    xorq    %r15, %r15          # k = 0

.Linner_k_1:
    # k = %r15
    cmpq    %rdx, %r15
    jge     .Lafter_k_1

    # Load A[i][k] = A_i + k * 8
    movq    %r11, %rax
    movq    %rdx, %r15_tmp      # Hmm, I need to save k
    # Let me restructure. I'll use a different approach.
    # Let me just use simple indexing.

    # Actually let me restart with cleaner register usage.
    # I'll use:
    # %rax = i
    # %rbx = j
    # %r15 = k
    # %r12 = A (saved)
    # %r13 = B (saved) -- wait, I used r12 for B and r13 for C and r14 for D
    # Let me reload:
    # %r12 = B, %r13 = C, %r14 = D, %r10 = tmp, %r11 = A

    # Load A[i][k]: A + (i*nk + k)*8
    # We have A_i pointer already computed? Let me recompute each time for simplicity, or precompute.
    # Let me precompute A_i at the start of the i loop.

    # This is getting messy. Let me write it more carefully from scratch.

    # Let me just abort and write a clean version.
    jmp     .Lcleanup           # placeholder

.Lafter_k_1:
    # sum is in %xmm0
    # tmp[i][j] = alpha * sum
    # Load alpha
    # alpha was in %r8, but we may have clobbered it. Let me reload from stack.
    # alpha is at [rsp+48+40+...] wait, no.
    # Let me just reload alpha and beta from the original stack positions.
    # Actually, I should save alpha and beta to memory or use different registers.

    # This approach is getting complicated. Let me rewrite the whole thing.
    jmp     .Lcleanup

.Lnext_i_1:
    incq    %rax
    jmp     .Louter_i_1

.Ldone_phase1:
    # Phase 2: D = beta * D + tmp * C
    # for i in 0..ni-1
    #   for j in 0..nl-1
    #     sum = 0
    #     for k in 0..nj-1
    #       sum += tmp[i][k] * C[k][j]
    #     D[i][j] = beta * D[i][j] + sum

    jmp     .Lcleanup

.Lcleanup:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Now let me actually implement this properly. I'll rewrite the entire function.

.text
.globl mm2
.type mm2, @function

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    # Load stack arguments
    # Entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=alpha, r9=beta
    # Stack: [tmp, A, B, C, D] at offsets 56,64,72,80,88 from current rsp
    movq    56(%rsp), %r10    # tmp
    movq    64(%rsp), %r11    # A
    movq    72(%rsp), %r12    # B
    movq    80(%rsp), %r13    # C
    movq    88(%rsp), %r14    # D

    # Save alpha and beta to memory since we might clobber r8/r9
    # Actually, let's just use them carefully or reload.
    # Store alpha and beta on stack for safekeeping
    movsd   (%r8), (%r8)      # no-op, just to be safe about register type
    # Actually alpha and beta are in xmm? No, they're passed as arguments.
    # In System V, floating point args go in xmm0, xmm1, etc.
    # Wait! The function signature has double alpha, double beta as 5th and 6th args.
    # In System V x86-64, the first 8 integer args go in registers, and floating point
    # args go in xmm registers. But here, ni,nj,nk,nl are integers (4 regs), then
    # alpha,beta are doubles. So:
    #   rdi=ni, rsi=nj, rdx=nk, rcx=nl
    #   xmm0=alpha, xmm1=beta
    # Then tmp,A,B,C,D are on stack.
    #
    # Wait, but the problem says the arguments are (long ni, long nj, long nk, long nl,
    # double alpha, double beta, double *tmp, ...). In System V, integers and pointers
    # go in integer registers, floats go in xmm. The order is: first 6 integer/pointer
    # args in rdi,rsi,rdx,rcx,r8,r9, and first 8 float args in xmm0-xmm7.
    #
    # So: ni=rdi, nj=rsi, nk=rdx, nl=rcx, alpha=xmm0, beta=xmm1,
    #     tmp=r8, A=r9, B=[rsp+8], C=[rsp+16], D=[rsp+24]
    #
    # Wait, but the problem statement shows the C signature with 10 args. Let me re-examine.
    # In the System V ABI, integer/pointer args are passed in:
    #   rdi, rsi, rdx, rcx, r8, r9, then stack
    # Floating point args are passed in:
    #   xmm0, xmm1, ..., then stack
    #
    # The argument list is: ni, nj, nk, nl (4 ints), alpha, beta (2 doubles),
    # tmp, A, B, C, D (5 pointers)
    #
    # Integer/pointer args: ni, nj, nk, nl, tmp, A, B, C, D -> 9 total
    #   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A, [rsp]=B, [rsp+8]=C, [rsp+16]=D
    # Float args: alpha, beta
    #   xmm0=alpha, xmm1=beta
    #
    # So I had it wrong before. Let me redo:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # r8=tmp, r9=A
    # [rsp+8]=B, [rsp+16]=C, [rsp+24]=D
    # xmm0=alpha, xmm1=beta

    # I already pushed 6 registers and did subq $16. Let me reload properly.
    # The stack arguments are relative to the entry rsp, which is now rsp + 48 + 16 = rsp+64
    # Actually: 6 pushes = 48 bytes, subq $16 = 16 more. So entry_rsp = rsp + 64.
    # B is at entry_rsp + 8 = rsp + 72
    # C is at entry_rsp + 16 = rsp + 80
    # D is at entry_rsp + 24 = rsp + 88

    movq    72(%rsp), %r12    # B
    movq    80(%rsp), %r13    # C
    movq    88(%rsp), %r14    # D

    # Now:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = tmp
    # %r9  = A
    # %r12 = B
    # %r13 = C
    # %r14 = D
    # %xmm0 = alpha
    # %xmm1 = beta

    # Save alpha and beta to stack since we'll clobber xmm registers
    movsd   %xmm0, -8(%rbp)   # Wait, rbp isn't set up yet properly.
    # Let me use the reserved space. We did subq $16, so we have 16 bytes.
    # Let's use rsp+0 and rsp+8 for alpha and beta.
    movsd   %xmm0, (%rsp)     # alpha
    movsd   %xmm1, 8(%rsp)    # beta

    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # for i = 0 to ni-1
    #   for j = 0 to nj-1
    #     sum = 0.0
    #     for k = 0 to nk-1
    #       sum += A[i*nk + k] * B[k*nj + j]
    #     tmp[i*nj + j] = alpha * sum

    # We'll use:
    # %rax = i
    # %rbx = j (saved, free to use)
    # %r15 = k

    xorq    %rax, %rax        # i = 0

.Lphase1_i:
    cmpq    %rdi, %rax
    jge     .Lphase1_done

    # Compute base pointer for row i of A: A + i*nk*8
    movq    %rdx, %r15
    imulq   %rax, %r15        # r15 = i * nk
    salq    $3, %r15
    addq    %r9, %r15         # r15 = &A[i][0]

    xorq    %rbx, %rbx        # j = 0

.Lphase1_j:
    cmpq    %rsi, %rbx
    jge     .Lphase1_next_i

    # Accumulate sum for tmp[i][j]
    xorpd   %xmm0, %xmm0      # sum = 0

    xorq    %r15, %r15        # k = 0
    # Wait, I used r15 for A row base. Let me use a different register.
    # Let me use %rax for i (outer), and recompute A row base each i iteration.
    # For k, I'll use a different reg. Let me use %r15 for k and compute A row base differently.
    # Actually, I already computed A row base into r15. Let me save it.
    # Hmm, this is getting tangled. Let me use:
    # %rax = i, %rbx = j, and for k I'll use a local computation.

    # Let me restructure: I'll compute A_row_base at the i level and store in a register I don't need.
    # I'll use %r15 for k.
    # A_row_base needs to be preserved across the j and k loops. Let me use %r12? No, that's B.
    # I have limited registers. Let me just recompute A[i][k] each time: A + (i*nk+k)*8.

    xorq    %r15, %r15        # k = 0

.Lphase1_k:
    cmpq    %rdx, %r15
    jge     .Lphase1_after_k

    # A[i][k] = *(A + i*nk + k)
    movq    %rdi, %r14_tmp    # I need to be careful. Let me use explicit computation.
    # Actually, let me just compute the address directly.
    # addr_A = r9 + (rax * rdx + r15) * 8
    # I'll use imul for this.

    # Load A[i][k]
    movq    %rax, %r11_tmp    # Hmm, I keep running into register conflicts.

    # You know what, let me just use a simple approach and accept the performance hit.
    # I'll compute indices each time.

    # A[i][k]:
    #   offset = (i * nk + k) * 8
    movq    %rax, %r11        # save i to r11 temporarily? No, r11 is A.
    # Let me use the stack to save/restore or just be more careful.

    # I'll use:
    # %rax = i
    # %rbx = j
    # %r15 = k
    # For temporary computations, I can use %r10 (tmp pointer) is safe in the inner loop? No.
    # Let me just push/pop or use memory.

    # Simplest: compute index = i*nk + k, then multiply by 8, add to A.
    # I'll do this with a couple of instructions using registers I can spare.
    # In the k loop, I only need rax (i), rdx (nk), r15 (k), and A pointer (r9).
    # I can use %rax for i, but I need it preserved. Let me save i to a memory location or use a reg I'm not using.
    # Actually, %rax is i and I need it for the i loop. In the k loop, I don't modify rax.
    # Similarly, rdx (nk) and r15 (k) are fine.

    # Compute A[i][k] address:
    #   tmp_idx = i * nk + k
    #   addr = A + tmp_idx * 8
    movq    %rax, %r10        # r10 = i (temp, will restore r10 later)
    imulq   %rdx, %r10        # r10 = i * nk
    addq    %r15, %r10        # r10 = i*nk + k
    salq    $3, %r10
    addq    %r9, %r10         # r10 = &A[i][k]
    movsd   (%r10), %xmm2     # xmm2 = A[i][k]

    # B[k][j]:
    #   addr = B + (k * nj + j) * 8
    movq    %r15, %r10
    imulq   %rsi, %r10        # r10 = k * nj
    addq    %rbx, %r10        # r10 = k*nj + j
    salq    $3, %r10
    addq    %r12, %r10        # r10 = &B[k][j]
    movsd   (%r10), %xmm3     # xmm3 = B[k][j]

    mulsd   %xmm3, %xmm2      # xmm2 = A[i][k] * B[k][j]
    addsd   %xmm2, %xmm0      # sum += product

    incq    %r15
    jmp     .Lphase1_k

.Lphase1_after_k:
    # sum is in %xmm0
    # Load alpha from stack
    movsd   (%rsp), %xmm1
    mulsd   %xmm1, %xmm0      # xmm0 = alpha * sum

    # Store to tmp[i][j]
    #   addr = tmp + (i * nj + j) * 8
    movq    %rax, %r10
    imulq   %rsi, %r10
    addq    %rbx, %r10
    salq    $3, %r10
    addq    %r8, %r10         # r10 = &tmp[i][j]
    movsd   %xmm0, (%r10)

    # Restore r10 to tmp pointer (it was clobbered)
    # Actually, r8 is tmp, r10 was a temp. I don't need r10 to be tmp.
    # Let me continue.

    incq    %rbx
    jmp     .Lphase1_j

.Lphase1_next_i:
    incq    %rax
    jmp     .Lphase1_i

.Lphase1_done:
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # for i = 0 to ni-1
    #   for j = 0 to nl-1
    #     sum = 0.0
    #     for k = 0 to nj-1
    #       sum += tmp[i][k] * C[k][j]
    #     D[i][j] = beta * D[i][j] + sum

    xorq    %rax, %rax        # i = 0

.Lphase2_i:
    cmpq    %rdi, %rax
    jge     .Lphase2_done

    xorq    %rbx, %rbx        # j = 0

.Lphase2_j:
    cmpq    %rcx, %rbx        # j < nl
    jge     .Lphase2_next_i

    xorpd   %xmm0, %xmm0      # sum = 0
    xorq    %r15, %r15        # k = 0

.Lphase2_k:
    cmpq    %rsi, %r15        # k < nj
    jge     .Lphase2_after_k

    # tmp[i][k] = *(tmp + (i*nj + k)*8)
    movq    %rax, %r10
    imulq   %rsi, %r10
    addq    %r15, %r10
    salq    $3, %r10
    addq    %r8, %r10         # &tmp[i][k]
    movsd   (%r10), %xmm2

    # C[k][j] = *(C + (k*nl + j)*8)
    movq    %r15, %r10
    imulq   %rcx, %r10
    addq    %rbx, %r10
    salq    $3, %r10
    addq    %r13, %r10        # &C[k][j]
    movsd   (%r10), %xmm3

    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    incq    %r15
    jmp     .Lphase2_k

.Lphase2_after_k:
    # sum is in %xmm0
    # D[i][j] = beta * D[i][j] + sum
    # Load D[i][j]
    movq    %rax, %r10
    imulq   %rcx, %r10
    addq    %rbx, %r10
    salq    $3, %r10
    addq    %r14, %r10        # &D[i][j]
    movsd   (%r10), %xmm1

    # Load beta
    movsd   8(%rsp), %xmm2
    mulsd   %xmm2, %xmm1      # xmm1 = beta * D[i][j]

    addsd   %xmm0, %xmm1      # xmm1 = beta*D[i][j] + sum

    movsd   %xmm1, (%r10)    # D[i][j] = result

    incq    %rbx
    jmp     .Lphase2_j

.Lphase2_next_i:
    incq    %rax
    jmp     .Lphase2_i

.Lphase2_done:
    # Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
