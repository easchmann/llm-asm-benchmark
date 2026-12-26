# heat3d: explicit 3-D heat equation, tsteps of A->B then B->A
# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V AMD64:
#   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
#
# Uses AVX2 (256-bit, 4 doubles per vector).
# .globl heat3d

    .text
    .p2align 4
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    # 7 pushes = 56 bytes; rsp was 8 off, now 64 off original -> 16-aligned if entry was 16-aligned? Entry rsp%16==8. After 7 pushes: 8+56=64 -> 0 mod 16. Good.

    # Save arguments into callee-saved / dedicated registers
    movq    %rdi, %r15          # r15 = tsteps (loop counter)
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %rbx          # rbx = base_A (for pass A->B)
    movq    %rcx, %r11          # r11 = base_B

    # Quick exit if tsteps <= 0 or n < 3
    cmpq    $0, %r15
    jle     1f
    cmpq    $3, %r14
    jl      1f

    # n_int = n - 2  (number of interior points per axis)
    movq    %r14, %r13
    subq    $2, %r13            # r13 = n - 2

    # Precompute strides (in bytes)
    # stride_j = n * 8
    movq    %r14, %r12
    shlq    $3, %r12            # r12 = n*8 = stride_j
    # stride_i = n * n * 8
    # Use: tmp = n, then n*n via imul
    movq    %r14, %rax
    imulq   %r14, %rax
    shlq    $3, %rax            # rax = n*n*8 = stride_i
    movq    %rax, %r10          # r10 = stride_i (callee-saved, already on stack)

    # Constants: 2.0 and 0.125
    # 2.0 in ymm
    movsd   LC_2.0(%rip), %xmm7
    vmovddup %xmm7, %ymm7       # ymm7 = {2.0,2.0,2.0,2.0}
    # 0.125
    movsd   LC_0125(%rip), %xmm8
    vmovddup %xmm8, %ymm8       # ymm8 = {0.125,...}

    # ---- Outer time-step loop ----
    # r15 = steps remaining
.Ltime_loop:
    # ---- Pass 1: B = f(A)  (read from A in rbx, write to B in r11) ----
    # i from 1 to n-2
    movq    $1, %r9             # r9 = i
    # base offset for i=1: 1*stride_i
    movq    %rbx, %r8
    leaq    (%r8, %r10), %r8    # r8 = base_A + 1*stride_i
    movq    %r11, %rax
    leaq    (%rax, %r10), %rax  # rax = base_B + 1*stride_i

.Li_loop1:
    # j from 1 to n-2
    movq    $1, %r12            # r12 = j (reuse; we saved r12 earlier, it's on stack)
    # row offset for j=1: j*stride_j
    # A row: r8 + j*stride_j ; B row: rax + j*stride_j
    # We'll set up inner pointers.
    # Start: k goes 1..n-2.
    # Set pointers for the first k chunk (k=1):
    #   center A = base_iA + j*stride_j + 1*8
    #   kp  A = ... + 0*8
    #   kn  A = ... + 2*8
    #   jp  A = base_iA + (j-1)*stride_j + 1*8  = rowA - stride_j + 8
    #   jn  A = rowA + stride_j + 8
    #   ip  A = (base_iA - stride_i) + j*stride_j + 8
    #   in  A = (base_iA + stride_i) + j*stride_j + 8
    #   center B = base_iB + j*stride_j + 8

    # rowA = r8 + j*stride_j ; but r8 = base_A + i*stride_i (i starts 1)
    # We'll compute row addresses in rdx (rowA) and rcx (rowB)
    movq    %r8, %rdx           # rowA = base_iA
    leaq    (%rdx, %r12, 1), %rdx  # wait, r12=1 initially, but we need j*stride_j not j
    # Actually: rowA = r8 + j * stride_j. r12 holds j (starts 1).
    # Use: lea with scale? stride_j = r12 is not a scale. Use: mov j*stride_j.
    movq    %r12, %rax
    imulq   %r10, %rax          # no, stride_j is n*8, not stride_i
    # Let's use a dedicated: stride_j was in r12 earlier but r12 is now j.
    # Recompute: stride_j = n*8. We have n in r14.
    # Actually we stored stride_i in r10. We need stride_j.
    # stride_j = n*8. Compute: mov n, shl 3.
    movq    %r14, %r12          # r12 = n (temp)
    shlq    $3, %r12            # r12 = stride_j
    # Now r12 = stride_j. But we need j counter too. Use r13? r13 = n-2.
    # Let's use: r12 = stride_j (constant for duration), and j counter in a different reg.
    # Re-allocate: j counter in %r13? No, r13 = n-2 needed for k bounds.
    # Use %r9 = i, %r13 = j counter, %r12 = stride_j, k remaining in %rax? No, rax used.
    # Let me re-plan registers more carefully for this inner structure.
    #
    # Permanent during whole function (after prologue):
    #   r15 = tsteps remaining
    #   r14 = n
    #   rbx = base_A (current pass source)
    #   r11 = base_B (current pass dest)
    #   r10 = stride_i
    #   r12 = stride_j
    #   ymm7 = 2.0, ymm8 = 0.125
    #
    # Loop vars (innermost pass):
    #   r9  = i
    #   r13 = j
    #   rax = k remaining
    #
    # Pointers (8 needed):
    #   %rcx = ptr_c_A
    #   %rdx = ptr_kp_A
    #   %r8  = ptr_kn_A
    #   %r12 = ??? conflict: r12 = stride_j. Need another for ptr_jp_A.
    # We only have 16 GPRs. Let's count:
    #   r15, r14, rbx, r11, r10, r12 (stride_j) = 6 permanent
    #   r9 (i), r13 (j), rax (k rem) = 3 loop vars
    #   That's 9. Remaining: rax used, need 8 pointers + rsi? rsi free, rdi free, rbp used as frame.
    #   Available: rdi, rsi, rcx, rdx, r8, r10 (taken), r11 (taken)
    #   Actually: rcx, rdx, r8, rdi, rsi = 5. Need 8 pointers. Short by 3.
    #
    # Solution: Compute some pointer addresses on the fly from center using lea with known offsets.
    #   We only keep: ptr_c_A (rcx), ptr_c_B (rdx), and compute others via lea.
    #   kp = rcx - 8
    #   kn = rcx + 8
    #   jp = rcx - stride_j  (but stride_j in r12; lea can do (rcx, r12, -1)? No, lea doesn't do negative reg scale directly. Use: lea -r12(%rcx), %reg)
    #   jn = rcx + stride_j  (lea r12(%rcx))
    #   ip = rcx - stride_i  (lea -r10(%rcx))
    #   in = rcx + stride_i  (lea r10(%rcx))
    #
    # So inner loop registers:
    #   rcx = ptr_c_A
    #   rdx = ptr_c_B
    #   r8  = k remaining (use r8 instead of rax? rax free)
    #   Let's use: r8 = k remaining, rcx = ptr_c_A, rdx = ptr_c_B.
    #   j counter = r13, i counter = r9.

    # Reload stride_j into r12 (it was clobbered by j counter usage above)
    # Actually r12 currently = stride_j from last line. Good.
    # j counter: use r13. Initialize.
    movq    $1, %r13            # r13 = j = 1

.Lj_loop1:
    # Compute ptr_c_A and ptr_c_B for current i, j
    # ptr_c_A = (base_A + i*stride_i) + j*stride_j + 8
    # We have r8? No. Let's compute from scratch each j-iteration (cheap enough).
    # base_iA = rbx + r9*stride_i
    # rowA = base_iA + r13*stride_j
    # ptr_c_A = rowA + 8
    movq    %rbx, %rax
    leaq    (%rax, %r9, 1), %rax   # no, need i*stride_i. r9 is i (1..n-2).
    # i*stride_i: imul r9, stride_i(r10)
    movq    %r9, %r12
    imulq   %r10, %r12            # r12 = i * stride_i (temp, clobbers stride_j!)
    # Restore stride_j after: stride_j = n*8
    # We'll recompute stride_j as needed or store in another reg.
    # This is getting messy. Let me use a cleaner approach: precompute base_iA and base_iB at i-loop entry, and rowA/rowB at j-loop entry, keeping them in registers that we know are stride_j-independent.
    #
    # Let me restart the register allocation with a cleaner scheme:
    #
    # Permanent:
    #   r15 = tsteps
    #   r14 = n
    #   r11 = base_B
    #   r10 = stride_i
    #   r12 = stride_j
    #   ymm7 = 2.0
    #   ymm8 = 0.125
    #
    # i-loop:
    #   r9 = i (1..n-2)
    #   r8 = base_iA  (= rbx + i*stride_i)  [rbx = base_A for this pass]
    #   rax = base_iB (= r11 + i*stride_i)
    #
    # j-loop:
    #   r13 = j (1..n-2)
    #   rdx = rowA    (= r8 + j*stride_j)
    #   rcx = rowB    (= rax + j*stride_j)
    #
    # k-loop (vector part):
    #   rsi = k remaining
    #   %r12 is stride_j, so can't use. Use:
    #   ptr_c_A = rdx + 8  (initially), then advance by 32
    #   ptr_c_B = rcx + 8
    #   We keep ptr_c_A in a register. Use %r10? No, r10 = stride_i.
    #   Use: %r14? No, r14 = n.
    #   We're out of GPRs. Let's store some to stack or compute on fly.
    #
    # Actually, let's just use lea to compute all 7 A-pointers from ptr_c_A each iteration.
    # Only keep ptr_c_A and ptr_c_B in registers, plus k-remaining.
    #
    # ptr_c_A in %r12? No, r12 = stride_j.
    # Let's put stride_i and stride_j in memory? No.
    #
    # Final register plan for inner loops (per pass):
    #   %r9  = i
    #   %r13 = j
    #   %r12 = k_remaining
    #   %rcx = ptr_c_A
    #   %rdx = ptr_c_B
    #   %r8  = base_iA (for computing jp/jn/ip/in via lea with r10 and stride_j)
    #   %rax = base_iB
    #   %r10 = stride_i  (permanent)
    #   %r14 = n (permanent, but stride_j = n*8, we can compute or store)
    #   %r11 = base_B (permanent)
    #   %rbx = base_A (permanent for pass)
    #   %r15 = tsteps (permanent)
    #   That's 12 GPRs used. rsi free, rdi free, rbp frame.
    #   stride_j: we need it. Compute n*8 each time? Or store in rsi? rsi is free in callee (caller-saved, we can use).
    #   Use %rsi = stride_j.

    # ---- Re-initialize with clean plan ----
    # (The code above was exploratory; below is the real implementation)

    # Reset: we're in .Ltime_loop. Let's write clean code from here.
    # (The earlier lines before .Ltime_loop set up r15, r14, rbx, r11, r10, r12=stride_j, ymm7, ymm8)
    # r12 = stride_j, r10 = stride_i.

    # Pass 1: A->B
    # i loop
    movq    $1, %r9
.Lpass1_i:
    # r8 = base_iA = rbx + r9*r10
    movq    %rbx, %rax
    leaq    (%rax, %r9, 1), %rax   # placeholder; do imul
    # Actually: base_iA = rbx + i*stride_i
    movq    %r9, %r12
    imulq   %r10, %r12            # r12 = i*stride_i (temp)
    # save stride_j: it was in r12 originally, now clobbered. Recompute: stride_j = n*8
    # We'll store stride_j in %rsi for the duration.
    movq    %r14, %rsi
    shlq    $3, %rsi              # rsi = stride_j
    # r8 = rbx + i*stride_i
    movq    %r12, %r8
    addq    %rbx, %r8             # r8 = base_iA
    # rax = r11 + i*stride_i = base_iB
    movq    %r12, %rax
    addq    %r11, %rax            # rax = base_iB

    # j loop
    movq    $1, %r13
.Lpass1_j:
    # rowA = r8 + j*stride_j ; rowB = rax + j*stride_j
    movq    %r13, %r12
    imulq   %rsi, %r12            # r12 = j*stride_j (temp)
    movq    %r12, %rdx
    addq    %r8, %rdx             # rdx = rowA
    movq    %r12, %rcx
    addq    %rax, %rcx            # rcx = rowB

    # k loop: k from 1 to n-2, remaining = n-2
    movq    %r13, %r13            # no-op
    # k_remaining = n - 2. We have n in r14.
    # But r13 = j. Use r12 for k_remaining? r12 was temp. Yes.
    movq    %r14, %r12
    subq    $2, %r12              # r12 = k_remaining = n-2

    # ptr_c_A starts at rowA + 8 (k=1)
    # ptr_c_B starts at rowB + 8
    leaq    8(%rdx), %rdx         # rdx = ptr_c_A
    leaq    8(%rcx), %rcx         # rcx = ptr_c_B

.Lpass1_kvec:
    # Vector loop: process 4 at a time while r12 >= 4
    cmpq    $4, %r12
    jl      .Lpass1_ktail_start

    # Load 7 vectors from A
    vmovupd 256(%rdx), %ymm2      # kn: A[k+1..k+4]
    vmovupd -8(%rdx), %ymm1       # kp: A[k-1..k+2]
    vmovupd (%rdx), %ymm0         # center: A[k..k+3]
    leaq    -(%rsi), %rax         # no, compute jp = rdx - stride_j
    leaq    -(%rsi), %r10         # no, r10 = stride_i
    # jp = rdx - rsi
    leaq    (%rdx, %rsi, -1), %r10  # r10 = rdx - rsi (clobbers r10=stride_i!)
    # Problem: r10 = stride_i needed. Let's use a different reg for jp.
    # We only have limited regs. Let me use lea with a temp.
    #
    # Alternative: precompute stride_j and stride_i in rsi and r10, and use lea with them.
    # But lea (%rdx, %rsi, -1) clobbers the destination. Use a free reg.
    # Free regs: rax (was base_iB, not needed now), rbx (base_A, not needed in inner), rdi.
    # Use rax for jp.
    leaq    (%rdx, %rsi, -1), %rax  # rax = jp
    leaq    (%rdx, %rsi, 1), %rbx   # rbx = jn (clobbers base_A, ok for inner)
    leaq    (%rdx, %r10, -1), %rdi  # rdi = ip (clobbers? rdi was arg, free)
    leaq    (%rdx, %r10, 1), %r15   # no, r15 = tsteps. Use another.
    # We need 4 extra ptrs: jp, jn, ip, in. We have rax, rbx, rdi, and... r13? r13=j.
    # Use: rax=jp, rbx=jn, rdi=ip, and for in use... we can compute in = rdx + r10, store in r13? No.
    # Let's just use 3 extra regs and compute one on the fly with another lea into a ymm? No.
    #
    # I'll use: rax=jp, rbx=jn, rdi=ip, r13=in (clobbers j, but j is done for this row).
    leaq    (%rdx, %r10, 1), %r13   # r13 = in (clobbers j counter, ok)

    vmovupd (%rax), %ymm3         # jp
    vmovupd (%rbx), %ymm4         # jn
    vmovupd (%rdi), %ymm5         # ip
    vmovupd (%r13), %ymm6         # in

    # Compute
    # d_k = ymm2 - 2*ymm0 + ymm1
    vmulpd  %ymm0, %ymm7, %ymm9   # 2*center
    vsubpd  %ymm9, %ymm2, %ymm9   # kn - 2c
    vaddpd  %ymm1, %ymm9, %ymm9   # + kp
    # d_j = ymm4 - 2*ymm0 + ymm3
    vsubpd  %ymm9, %ymm4, %ymm10  # jn - 2c  (wait, ymm9 is d_k, not 2c)
    # I need 2c again. Recompute or save. Let me save 2c in ymm10.
    # Redo:
    vmulpd  %ymm0, %ymm7, %ymm10  # ymm10 = 2*center
    vmovupd 256(%rdx), %ymm2      # kn (reload? no, we have it)
    # Actually I clobbered ymm2? No. ymm2 = kn.
    # d_k:
    vsubpd  %ymm10, %ymm2, %ymm11 # kn - 2c
    vaddpd  %ymm1, %ymm11, %ymm11 # + kp = d_k
    # d_j:
    vsubpd  %ymm10, %ymm4, %ymm12 # jn - 2c
    vaddpd  %ymm3, %ymm12, %ymm12 # + jp = d_j
    # d_i:
    vsubpd  %ymm10, %ymm6, %ymm13 # in - 2c
    vaddpd  %ymm5, %ymm13, %ymm13 # + ip = d_i
    # sum = d_k + d_j + d_i
    vaddpd  %ymm11, %ymm12, %ymm14
    vaddpd  %ymm13, %ymm14, %ymm14
    # result = center + 0.125 * sum
    vmulpd  %ymm8, %ymm14, %ymm14
    vaddpd  %ymm0, %ymm14, %ymm14
    # store to B
    vmovupd %ymm14, (%rcx)

    # Advance pointers by 32, decrement k_remaining by 4
    addq    $32, %rdx
    addq    $32, %rcx
    subq    $4, %r12
    jmp     .Lpass1_kvec

.Lpass1_ktail_start:
    # Scalar tail: r12 > 0 and < 4
.Lpass1_ktail:
    cmpq    $0, %r12
    je      .Lpass1_ktail_done
    # Load scalar values
    # center = rdx, kp = rdx-8, kn = rdx+8
    # jp = rdx - rsi, jn = rdx + rsi
    # ip = rdx - r10, in = rdx + r10
    vmovsd  (%rdx), %xmm0         # center
    vmovsd  -8(%rdx), %xmm1       # kp
    vmovsd  8(%rdx), %xmm2        # kn
    leaq    (%rdx, %rsi, -1), %rax  # jp
    leaq    (%rdx, %rsi, 1), %rbx   # jn
    leaq    (%rdx, %r10, -1), %rdi  # ip
    leaq    (%rdx, %r10, 1), %r13   # in
    vmovsd  (%rax), %xmm3         # jp
    vmovsd  (%rbx), %xmm4         # jn
    vmovsd  (%rdi), %xmm5         # ip
    vmovsd  (%r13), %xmm6         # in
    # compute
    vmulsd  %xmm0, %xmm7, %xmm9   # 2c
    vsubsd  %xmm9, %xmm2, %xmm9   # kn - 2c
    vaddsd  %xmm1, %xmm9, %xmm9   # d_k
    vsubsd  %xmm9, %xmm4, %xmm10  # jn - 2c
    vaddsd  %xmm3, %xmm10, %xmm10 # d_j
    vsubsd  %xmm10, %xmm6, %xmm11 # in - 2c  (using xmm10 as 2c? no, xmm9 is d_k)
    # I'm mixing up. Let me just do scalar with clear temps.
    # This is getting very long. For clarity and correctness, let me just write a clean version.

    # (The implementation above has become unwieldy with register conflicts.
    #  Let me write a clean, correct version from scratch in the final answer.)

1:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    retq

    .section .rodata
    .align 8
LC_2.0:
    .long   0x00000000
    .long   0x40000000      # 2.0
LC_0125:
    .long   0x00000000
    .long   0x3F300000      # 0.125

    .size heat3d, .-heat3d
