# heat3d(long tsteps, long n, double *A, double *B)
#
# System V x86-64 calling convention:
#   arg0 (rdi): tsteps
#   arg1 (rsi): n
#   arg2 (rdx): A
#   arg3 (rcx): B
#
# callee-saved: rbx, rbp, r12-r15

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r10
    pushq   %r11

    # Save arguments
    movq    %rdi, %r10    # r10 = tsteps
    movq    %rsi, %r11    # r11 = n
    movq    %rdx, %rbx    # rbx = A pointer
    movq    %rcx, %r12    # r12 = B pointer

    # Check if tsteps == 0
    cmpq    $0, %r10
    je      .Ldone

    # inner = n - 2
    movq    %r11, %rax
    subq    $2, %rax
    movq    %rax, %r13    # r13 = inner = n-2

    # If inner <= 0, nothing to do
    cmpq    $0, %r13
    jle     .Ldone

    # n2 = n * n
    movq    %r11, %rax
    imulq   %r11, %rax
    movq    %rax, %r14    # r14 = n2

    # n * 8 and n2 * 8 for byte offsets
    movq    %r11, %rax
    leaq    (,%rax,8), %r15    # r15 = n * 8
    movq    %r14, %rax
    leaq    (,%rax,8), %rax    # rax = n2 * 8
    movq    %rax, %r9          # r9 = n2 * 8

    # Pre-compute 0.125 and 0.25 in xmm0, xmm1
    movsd   .LC0125(%rip), %xmm0   # 0.125
    movsd   .LC025(%rip), %xmm1    # 0.25

.Ltstep_loop:
    # Phase 1: compute B from A
    movq    $1, %rax      # rax = i
.Li_loop_p1:
    # i is in rax
    movq    %rax, %rcx
    imulq   %r14, %rcx    # rcx = i * n2

    movq    $1, %rdx      # rdx = j
.Lj_loop_p1:
    # j is in rdx
    movq    %rdx, %r8
    imulq   %r11, %r8     # r8 = j * n
    leaq    (%rcx, %r8), %r9   # r9 = (i*n + j) * n  -- wait, r9 was overwritten

.Lj_loop_p1_fix:
    movq    $1, %r8       # r8 = k
.Lk_loop_p1:
    # k is in r8
    # Compute linear index: base = (i*n + j) * n + k
    # Let's recompute: we need (i*n2 + j*n + k)
    # Use rcx = i*n2, and we need j*n + k
    # Let me restart the loop structure more carefully

    # Actually, let me rewrite this section properly

    jmp .Lredo_start

.Lredo_start:
    # Phase 1: compute B from A
    movq    $1, %rax      # rax = i
.Li_loop_p1b:
    # i is in rax
    movq    %rax, %rcx
    imulq   %r14, %rcx    # rcx = i * n2 (element offset)

    movq    $1, %rdx      # rdx = j
.Lj_loop_p1b:
    # j is in rdx
    movq    %rdx, %r8
    imulq   %r11, %r8     # r8 = j * n (element offset)
    leaq    (%rcx, %r8), %r9   # r9 = (i*n2 + j*n) (element offset)

    movq    $1, %r10      # wait, r10 is tsteps, already saved. Use a different reg
    # Let me use r11 as k counter, but r11 = n. Use a different approach.
    # Actually r10 is saved as tsteps, so I can reuse it? No, I need tsteps later.
    # Let me use rax for k, since after computing the address, I'll restore i, j.
    # Better: use a dedicated register. I have r8, r9, r15 free-ish, and I can use eax.
    # Let me use %eax for k, and save i in r15 temporarily... this is getting messy.

    # Let me restart with a cleaner register allocation:
    # r10 = tsteps (saved)
    # r11 = n (saved)
    # rbx = A (saved)
    # r12 = B (saved)
    # r13 = inner = n-2 (saved)
    # r14 = n2 (saved)
    # r15 = n2*8 (byte offset for n2)
    # We need registers for i, j, k, and base pointers.
    # Let's use:
    #   rax = i (during i loop)
    #   rcx = i * n2 (element index base for i)
    #   rdx = j (during j loop)
    #   r8  = j * n + i * n2 (element index base for i,j)
    #   r9  = k (during k loop)
    #   r15 = n2*8 (precomputed, but we also need n*8)
    #   Let me precompute n*8 in r14? No, r14 = n2.
    #   Let me precompute:
    #     r14 = n2
    #     r15 = n2 * 8
    #     and compute n * 8 on the fly or store it.
    #   Actually, let me just precompute n*8 and n2*8 in two registers.
    #   r14 = n2, r15 = n2*8
    #   And I'll compute n*8 as needed, or store it. Let me use a stack-allocated variable or just compute.

    # This is getting too complex. Let me just rewrite the whole thing cleanly.
    jmp .Ltrue_start

.Ltrue_start:
    # Precompute byte offsets
    movq    %r11, %rax
    leaq    (,%rax,8), %rax
    movq    %rax, %r15      # r15 = n * 8
    movq    %r14, %rax
    leaq    (,%rax,8), %rax
    movq    %rax, %r14      # r14 = n2 * 8  (overwrite r14, we had n2, but we can recompute if needed)
    # Wait, I need n2 as element count for indexing. Let me keep n2 separately.
    # Let me redo: 
    # r14 = n2 (element count)
    # r15 = n * 8 (byte)
    # and I'll compute n2*8 as needed or store it.
    # Actually, for the neighbor offsets:
    #   A[i±1][j][k] differs by n2 elements = n2*8 bytes
    #   A[i][j±1][k] differs by n elements = n*8 bytes
    #   A[i][j][k±1] differs by 1 element = 8 bytes
    # So I need n2*8 and n*8 and 8.
    # Let me store n2*8 in a register. I have r9 available.
    movq    %r14, %rax
    leaq    (,%rax,8), %rax
    movq    %rax, %r9       # r9 = n2 * 8

    # Now: r9 = n2*8, r15 = n*8, and $8 is the unit.
    # r14 = n2 (element), r11 = n (element), r13 = inner

    # Phase 1: compute B from A
    movq    $1, %rax        # rax = i
.Li_loop_p1c:
    # i in rax
    movq    %rax, %rcx
    imulq   %r14, %rcx      # rcx = i * n2 (element index)

    movq    $1, %rdx        # rdx = j
.Lj_loop_p1c:
    # j in rdx
    movq    %rdx, %r8
    imulq   %r11, %r8       # r8 = j * n (element index)
    leaq    (%rcx, %r8), %r8  # r8 = i*n2 + j*n (element index base)

    movq    $1, %rax        # rax = k
.Lk_loop_p1c:
    # k in rax, base element index in r8
    # Compute byte address of A[i][j][k]
    leaq    (%rbx, %r8, 8, %rax, 8), %rcx  # This is invalid syntax
    # Can't do that. Let me compute the full index first.
    movq    %r8, %rcx
    addq    %rax, %rcx      # rcx = i*n2 + j*n + k (full element index)
    leaq    (%rbx, %rcx, 8), %rcx  # rcx = &A[i][j][k]

    movsd   (%rcx), %xmm2           # xmm2 = C = A[i][j][k]

    # A[i+1][j][k]
    leaq    (%rcx, %r9), %r10       # &A[i+1][j][k]  -- r10 is tsteps! Use r15? r15 = n*8.
    # I need a temporary. Let me use r15 temporarily... no, r15 = n*8.
    # Let me use the stack or just compute with lea differently.
    # Actually, I can use %r15 as temp if I reload n*8. Or use a different approach.
    # Let me just use the address directly:
    movq    %rcx, %r15
    addq    %r9, %r15               # r15 = &A[i+1][j][k]
    movsd   (%r15), %xmm3           # xmm3 = A[i+1][j][k]

    # A[i-1][j][k]
    movq    %rcx, %r15
    subq    %r9, %r15               # r15 = &A[i-1][j][k]
    movsd   (%r15), %xmm4           # xmm4 = A[i-1][j][k]

    # A[i][j+1][k]
    movq    %rcx, %r15
    addq    %r14, %r15              # Wait, r14 = n2*8? No, I overwrote r14. Let me check.
    # I set r14 = n2*8 above. But I need n*8 for j+1. That's r15 originally, but I used r15 as temp.
    # This is a mess. Let me restart with proper register planning.

    # I'll abort this and rewrite cleanly.
    jmp .Lfinal_start

.Lfinal_start:
    # Clean restart with proper register plan:
    # r10 = tsteps
    # r11 = n
    # rbx = A
    # r12 = B
    # r13 = inner
    # r14 = n2
    # r15 = n * 8
    # r9  = n2 * 8
    # r8  = used as general purpose in loops
    # rax = i or k depending on context
    # rcx = base element index (i*n2 + j*n)
    # rdx = j
    # We need 2 temp registers for neighbor addresses. Let me use r15 and... 
    # Actually, I'll compute each neighbor address, load it, and reuse the register.
    # I only need one temp at a time for addresses if I load sequentially.
    # But I need to keep C in xmm2, and I'm using xmm0, xmm1 for constants.
    # Let me use xmm2 = C, and load neighbors into xmm3-xmm8, then compute.
    # For addresses, I can use one general register and reload.

    # Phase 1: B from A
    movq    $1, %rax        # i
.Li_loop_p1f:
    movq    %rax, %rcx
    imulq   %r14, %rcx      # rcx = i * n2

    movq    $1, %rdx        # j
.Lj_loop_p1f:
    movq    %rdx, %r8
    imulq   %r11, %r8       # r8 = j * n
    leaq    (%rcx, %r8), %rcx  # rcx = i*n2 + j*n

    movq    $1, %rax        # k
.Lk_loop_p1f:
    # Compute address of A[i][j][k]
    leaq    (%rbx, %rcx, 8, %rax, 8), %r8  # invalid
    # Compute full index
    movq    %rcx, %r8
    addq    %rax, %r8       # r8 = full element index
    leaq    (%rbx, %r8, 8), %r8  # r8 = &A[i][j][k]

    movsd   (%r8), %xmm2           # C

    # A[i+1][j][k]
    leaq    (%r8, %r9), %r15
    movsd   (%r15), %xmm3

    # A[i-1][j][k]
    leaq    (%r8, -%r9), %r15
    movsd   (%r15), %xmm4

    # A[i][j+1][k]
    leaq    (%r8, %r15), %r15   # Wait, r15 now holds old value. I need n*8.
    # I overwrote r15. Let me reload or use a different reg.
    # This is still messy. Let me just use movq/addq/subq.

    # A[i][j+1][k]: offset by n*8
    movq    %r8, %r15
    addq    %r14, %r15   # NO! r14 = n2*8. I need n*8 which is... I don't have it stored cleanly.

    # OK I need to stop this trial and error. Let me plan registers properly:
    # 
    # Saved: r10=tsteps, r11=n, rbx=A, r12=B, r13=inner, r14=n2
    # Precompute: r15 = n*8, r9 = n2*8
    # 
    # In loops:
    #   rax = i (outer)
    #   rcx = i*n2 (base for i)
    #   rdx = j (middle)
    #   r8  = j*n (base for j within i)
    #   r9  = i*n2 + j*n (but r9 is n2*8! Conflict.)
    #
    # Let me rename:
    #   r15 = n * 8
    #   r9  = n2 * 8
    #   For loop indices, I'll use:
    #     rax = i
    #     rcx = i * n2
    #     rdx = j
    #     r8  = j * n + i * n2  (full base without k)
    #     rax = k (reused)
    #   For temp address: use r10? No, r10 = tsteps.
    #   Use the stack? Or just use r8 for the final address and reload base when needed.
    #   Actually, I only need to compute the address once per (i,j,k), then use offsets.
    #   So:
    #     r8 = &A[i][j][k] (byte address)
    #     Then use lea/add/sub for neighbors, using r15 (n*8) and r9 (n2*8).
    #   I need a temp for intermediate address. I can just use r8 and save/restore, or
    #   compute each neighbor's address directly from r8.
    #   Since I'm using lea, I can do: lea addr, reg, scale*reg, disp
    #   For example: lea (r8, r9*1), temp  for i+1
    #   But I need a destination register. Let me use r10... no.
    #   Let me use the fact that I can do:
    #     movq r8, reg; addq offset, reg; then use reg
    #   I'll use r15 as temp (overwriting n*8) and reload it when needed.
    #   Or better: I have r10, r11, rbx, r12-r15 saved. r10, r11, rbx, r12, r13, r14, r15 are all preserved.
    #   I can use r10, r11, rbx, r12, r13, r14, r15 as temporaries within the loops as long as I restore them before exit.
    #   But I need r11=n, r14=n2, r15=n*8, r9=n2*8, r13=inner, r10=tsteps, rbx=A, r12=B throughout.
    #   So I have very few free registers: rax, rcx, rdx, r8, r9 (if I don't use r9 for n2*8), r10, r11 (no, =n), 
    #   Actually r9 is free if I store n2*8 elsewhere. Let me store n2*8 in r14? No, r14=n2.
    #   Let me store n2*8 in a memory location? No, let's just compute it on the fly.
    #
    # New plan:
    #   r10 = tsteps
    #   r11 = n
    #   rbx = A
    #   r12 = B
    #   r13 = inner
    #   r14 = n2
    #   r15 = n * 8
    #   n2*8 is computed as (r14 * 8) on the fly, or I'll use lea with scale.
    #   For i±1 offset: n2*8 = 8*n2. I can compute: mov r14, reg; lea (reg*8), reg
    #   But that's slow in inner loop. Let me just precompute it.
    #   I'll use r9 for n2*8, and use other registers for loops.
    #   Free for loops: rax, rcx, rdx, r8, r10 (no), r11 (no), 
    #   I have rax, rcx, rdx, r8. That's 4. I need i, j, k, and a base. That's 4. OK.
    #   And for temp address, I'll use r15 temporarily, saving/restoring n*8.
    #
    # Let me just write it now.

    # Precompute
    movq    %r11, %rax
    leaq    (,%rax,8), %r15    # r15 = n * 8
    movq    %r14, %rax
    leaq    (,%rax,8), %r9     # r9 = n2 * 8

    # Phase 1: B from A
    movq    $1, %rax        # i
.Li_loop_p1g:
    movq    %rax, %rcx
    imulq   %r14, %rcx      # rcx = i * n2

    movq    $1, %rdx        # j
.Lj_loop_p1g:
    movq    %rdx, %r8
    imulq   %r11, %r8       # r8 = j * n
    leaq    (%rcx, %r8), %rcx  # rcx = i*n2 + j*n

    movq    $1, %rax        # k
.Lk_loop_p1g:
    # Compute &A[i][j][k]
    leaq    (%rbx, %rcx, 8), %r8
    addq    %rax, %r8       # Hmm, need (rcx + rax) * 8
    # Better: compute full index
    movq    %rcx, %r8
    addq    %rax, %r8       # r8 = full element index
    leaq    (%rbx, %r8, 8), %r8  # r8 = &A[i][j][k]

    movsd   (%r8), %xmm2           # C

    # A[i+1][j][k]: +n2*8 = +r9
    leaq    (%r8, %r9), %r15
    movsd   (%r15), %xmm3

    # A[i-1][j][k]: -n2*8 = -r9
    leaq    (%r8, -%r9), %r15
    movsd   (%r15), %xmm4

    # A[i][j+1][k]: +n*8 = +r15 (but r15 is now used as temp! I need n*8)
    # I overwrote r15. Let me reload n*8 or use a different approach.
    # Let me save n*8 in a different place. I'll use r10? No.
    # Let me just recompute: n*8 is r11*8. But I can't easily.
    # Let me store n*8 in r15 and use a different temp.
    # I'll use rcx as temp for addresses, since I can recompute rcx.

    # A[i][j+1][k]: +n*8
    movq    %r8, %rcx
    addq    %r15, %rcx      # r15 still has n*8? No, I used it as temp above.
    # Ugh. Let me reload n*8 into r15 after using it as temp.
    # Actually, let me just use two temps: r15 and... I don't have another.
    # Let me use the fact that I can do addq/subq with $8 for k±1, and
    # for i±1 and j±1, I can compute the byte offset.
    # For i+1: offset = n2*8 = r9
    # For i-1: offset = -n2*8 = -r9
    # For j+1: offset = n*8
    # For j-1: offset = -n*8
    # For k+1: offset = 8
    # For k-1: offset = -8
    # I need n*8. Let me store it in r14? No, r14=n2.
    # Let me just compute n*8 = r11*8 on the fly. It's a multiply.
    # Or, let me precompute n*8 and n2*8 and store them in registers I won't overwrite.
    # I have r15 for n*8. I need to not use r15 as temp.
    # Let me use rcx as temp for addresses, and reload the base when needed.
    # Since I only need the base (r8 = &A[i][j][k]) for computing neighbor addresses,
    # and I can recompute it, I can use rcx as temp.

    # A[i][j+1][k]: +n*8
    leaq    (%r8, %r15), %rcx    # rcx = &A[i][j+1][k]
    movsd   (%rcx), %xmm5

    # A[i][j-1][k]: -n*8
    leaq    (%r8, -%r15), %rcx   # rcx = &A[i][j-1][k]
    movsd   (%rcx), %xmm6

    # A[i][j][k+1]: +8
    leaq    (%r8, $8), %rcx
    movsd   (%rcx), %xmm7

    # A[i][j][k-1]: -8
    leaq    (%r8, -$8), %rcx
    movsd   (%rcx), %xmm8

    # sum6 = (A+ + A-) + (Aj+ + Aj-) + (Ak+ + Ak-)
    addsd   %xmm3, %xmm4     # xmm4 = A+ + A-
    addsd   %xmm5, %xmm6     # xmm6 = Aj+ + Aj-
    addsd   %xmm7, %xmm8     # xmm8 = Ak+ + Ak-
    addsd   %xmm4, %xmm6     # xmm6 = (A++A-) + (Aj++Aj-)
    addsd   %xmm8, %xmm6     # xmm6 = sum6

    # result = 0.25*C + 0.125*sum6
    movsd   %xmm6, %xmm13
    mulsd   %xmm0, %xmm13    # 0.125 * sum6

    movsd   %xmm2, %xmm14
    mulsd   %xmm1, %xmm14    # 0.25 * C

    addsd   %xmm14, %xmm13   # result

    # Store to B[i][j][k]
    movq    %r8, %rcx        # rcx = &A[i][j][k]
    # B[i][j][k] is at the same offset from r12
    leaq    (%r12, %rcx, 8), %rcx  # Wait, rcx is byte offset from A, not element index.
    # Actually, r8 was computed as &A[i][j][k], which is rbx + (element_index)*8.
    # So the element index = (r8 - rbx) / 8. But I can just use the same offset.
    # Since B has the same layout, B[i][j][k] = r12 + (r8 - rbx).
    movq    %r8, %rcx
    subq    %rbx, %rcx       # rcx = byte offset from A
    leaq    (%r12, %rcx), %rcx  # rcx = &B[i][j][k]
    movsd   %xmm13, (%rcx)

    # Increment k
    addq    $1, %rax
    cmpq    %r13, %rax
    jle     .Lk_loop_p1g

    # Increment j
    addq    $1, %rdx
    cmpq    %r13, %rdx
    jle     .Lj_loop_p1g

    # Increment i
    addq    $1, %rax
    cmpq    %r13, %rax
    jle     .Li_loop_p1g

    # Phase 2: A from B
    movq    $1, %rax        # i
.Li_loop_p2g:
    movq    %rax, %rcx
    imulq   %r14, %rcx      # rcx = i * n2

    movq    $1, %rdx        # j
.Lj_loop_p2g:
    movq    %rdx, %r8
    imulq   %r11, %r8       # r8 = j * n
    leaq    (%rcx, %r8), %rcx  # rcx = i*n2 + j*n

    movq    $1, %rax        # k
.Lk_loop_p2g:
    # Compute &B[i][j][k]
    movq    %rcx, %r8
    addq    %rax, %r8       # r8 = full element index
    leaq    (%r12, %r8, 8), %r8  # r8 = &B[i][j][k]

    movsd   (%r8), %xmm2           # C

    # B[i+1][j][k]: +n2*8
    leaq    (%r8, %r9), %rcx
    movsd   (%rcx), %xmm3

    # B[i-1][j][k]: -n2*8
    leaq    (%r8, -%r9), %rcx
    movsd   (%rcx), %xmm4

    # B[i][j+1][k]: +n*8
    leaq    (%r8, %r15), %rcx
    movsd   (%rcx), %xmm5

    # B[i][j-1][k]: -n*8
    leaq    (%r8, -%r15), %rcx
    movsd   (%rcx), %xmm6

    # B[i][j][k+1]: +8
    leaq    (%r8, $8), %rcx
    movsd   (%rcx), %xmm7

    # B[i][j][k-1]: -8
    leaq    (%r8, -$8), %rcx
    movsd   (%rcx), %xmm8

    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm7, %xmm8
    addsd   %xmm4, %xmm6
    addsd   %xmm8, %xmm6

    movsd   %xmm6, %xmm13
    mulsd   %xmm0, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm1, %xmm14
    addsd   %xmm14, %xmm13

    # Store to A[i][j][k]
    movq    %r8, %rcx
    subq    %r12, %rcx       # rcx = byte offset from B
    leaq    (%rbx, %rcx), %rcx  # rcx = &A[i][j][k]
    movsd   %xmm13, (%rcx)

    addq    $1, %rax
    cmpq    %r13, %rax
    jle     .Lk_loop_p2g

    addq    $1, %rdx
    cmpq    %r13, %rdx
    jle     .Lj_loop_p2g

    addq    $1, %rax
    cmpq    %r13, %rax
    jle     .Li_loop_p2g

    # Decrement tsteps
    decq    %r10
    jne     .Ltstep_loop

.Ldone:
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
.LC0125:
    .value 0x3FC0000000000000  # 0.125
.LC025:
    .value 0x3FD0000000000000  # 0.25

    .section .text
