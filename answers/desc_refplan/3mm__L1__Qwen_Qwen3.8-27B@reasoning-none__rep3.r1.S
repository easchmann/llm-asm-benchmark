.text
.globl mm3
.type mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    subq    $16, %rsp

    # rsp+0:  pad
    # rsp+8:  ni
    # rsp+16: nj
    # rsp+24: nk
    # rsp+32: nl
    # rsp+40: nm
    # rsp+48: E
    # rsp+56: A
    # rsp+64: B
    # rsp+72: F
    # rsp+80: C
    # rsp+88: D
    # rsp+96: G

    movq    %rdi, 8(%rsp)
    movq    %rsi, 16(%rsp)
    movq    %rdx, 24(%rsp)
    movq    %rcx, 32(%rsp)
    movq    %r8,  40(%rsp)
    movq    %r9,  48(%rsp)
    movq    16(%rsp),  %rbx    # A
    movq    24(%rsp),  %r11    # B
    movq    32(%rsp),  %r10    # F
    movq    40(%rsp),  %r12    # C
    movq    48(%rsp),  %r13    # D
    movq    56(%rsp),  %r14    # G
    # Wait, let me re-map based on the plan or just use locals.
    # Let's stick to the plan's local storage to be safe.
    # Actually, let's just re-read the plan's mapping:
    # "A, B, F, C, D and G are on the stack at 8, 16, 24, 32, 40 and 48 bytes above rsp on entry."
    # Entry RSP had them. After pushq*6 (48 bytes), they are at +48.
    # After subq $48 (from plan) they would be at +96.
    # My current prologue:
    # push 6 regs (48 bytes). sub 16. Total 64 bytes.
    # Original args:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # stack args at old_rsp+8: A, old_rsp+16: B, old_rsp+24: F, old_rsp+32: C, old_rsp+40: D, old_rsp+48: G
    # old_rsp = current_rsp + 64 (6 pushes * 8 + 16 sub)
    # So A is at current_rsp + 64 + 8 = 72(%rsp)
    # B is at 80(%rsp)
    # F is at 88(%rsp)
    # C is at 96(%rsp)
    # D is at 104(%rsp)
    # G is at 112(%rsp)
    
    # Let's restart the local setup cleanly to avoid confusion.
    
    # Re-doing prologue logic for correctness:
    # 6 pushes = 48 bytes.
    # subq $16 = 16 bytes.
    # Total frame size = 64.
    # Old RSP = RSP + 64.
    # Args on old stack:
    # old_rsp + 0: return addr
    # old_rsp + 8: A
    # old_rsp + 16: B
    # old_rsp + 24: F
    # old_rsp + 32: C
    # old_rsp + 40: D
    # old_rsp + 48: G
    
    # So relative to current rsp:
    # A = 72(%rsp)
    # B = 80(%rsp)
    # F = 88(%rsp)
    # C = 96(%rsp)
    # D = 104(%rsp)
    # G = 112(%rsp)

    movq    72(%rsp), %rbx     # A
    movq    80(%rsp), %r11     # B
    movq    88(%rsp), %r10     # F
    movq    96(%rsp), %r12     # C
    movq    104(%rsp), %r13    # D
    movq    112(%rsp), %r14    # G

    # Sizes:
    # ni = 8(%rsp)
    # nj = 16(%rsp)
    # nk = 24(%rsp)
    # nl = 32(%rsp)
    # nm = 40(%rsp)
    # E  = 48(%rsp)

    # ===== Phase 1: E = A * B =====
    # E (ni x nj) = A (ni x nk) * B (nk x nj)
    # i < ni, j < nj, k < nk
    movq    8(%rsp), %r15      # r15 = ni
    movq    16(%rsp), %rax     # rax = nj
    movq    24(%rsp), %rcx     # rcx = nk
    movq    48(%rsp), %r9      # r9 = E

    xorl    %ebp, %ebp         # i
.L1_i:
    cmpl    %r15d, %ebp
    jge     .L1_done
    
    # Compute row pointers
    # E_row = E + i * nj
    imull   %eax, %ebp, %r10   # r10 = i * nj
    leaq    (%r9, %r10, 8), %r10  # r10 = E + i*nj
    # A_row = A + i * nk
    imull   %ecx, %ebp, %r8    # r8 = i * nk
    leaq    (%rbx, %r8, 8), %r8 # r8 = A + i*nk

    # Zero E_row
    xorl    %esi, %esi         # j
.L1_zero:
    cmpl    %eax, %esi
    jge     .L1_zd
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r10, %rsi, 8)
    incq    %rsi
    jmp     .L1_zero
.L1_zd:

    # K loop
    xorl    %esi, %esi         # k
.L1_k:
    cmpl    %ecx, %esi
    jge     .L1_ie

    # Load A[i][k]
    movsd   0(%r8, %rsi, 8), %xmm0

    # J loop
    xorl    %edx, %edx         # j
.L1_j:
    cmpl    %eax, %edx
    jge     .L1_kn

    # Load B[k][j]
    # B is nk x nj. Row k, col j.
    # Index = k * nj + j
    # We need k in a register for index calc?
    # esi is k.
    imull   %eax, %esi, %r11   # r11 = k * nj
    leaq    (%r11, %rdx, 8), %r11
    # Wait, r11 holds B pointer. I clobbered it.
    # Let's use a temp. We have rax (nj), rcx (nk), r15 (ni).
    # We are in inner loop.
    # Let's re-calculate B pointer correctly without clobbering B ptr if possible, 
    # or just reload/calc.
    # Actually, r11 IS B pointer in my setup. I shouldn't clobber it.
    # Let's use r12? No, r12 is C.
    # Let's use rax for index? No, rax is nj.
    # Let's just compute index in a scratch reg.
    # We have r10 (E row), r8 (A row).
    # Let's use r14? No, r14 is G.
    # Let's use r15? No, r15 is ni.
    # Let's use rcx? No, rcx is nk.
    # Let's use rbp? rbp is i.
    # Let's use esi? esi is k.
    # Let's use edx? edx is j.
    # We need a scratch for index.
    # Let's reload B ptr into a scratch? 
    # Or just compute: B_ptr + k*nj + j
    # B_ptr is in r11 (original). I clobbered it in previous draft.
    # In this draft, r11 is B.
    # Let's store B pointer in a local or just keep it safe.
    # I will use r14 as scratch for B index calc, but r14 is G.
    # Let's save G to stack? Or just use stack memory for scratch?
    # Or better: reorganize registers.
    
    # Let's reset register assignments for the loops to be safe.
    # Phase 1:
    # r15 = ni
    # rax = nj
    # rcx = nk
    # r9 = E
    # rbx = A
    # r11 = B
    # r10 = E_row (changes per i)
    # r8 = A_row (changes per i)
    # ebp = i
    # esi = k
    # edx = j
    # r14 = G (saved, unused in phase 1)
    # r12 = C (saved, unused in phase 1)
    # r13 = D (saved, unused in phase 1)
    
    # Inside J loop:
    # Need to access B[k][j].
    # B is in r11.
    # Index = k * nj + j.
    # k = esi. nj = rax. j = edx.
    # imull %eax, %esi, %r14 # r14 = k * nj (clobbers G ptr, but we don't need G in Phase 1)
    # leaq (%r14, %rdx, 8), %r14
    # movsd 0(%r11, %r14, 8), %xmm1
    
    # Let's rewrite the inner loop carefully.

.L1_j2:
    imull   %eax, %esi, %r14   # r14 = k * nj (r14 is G ptr, clobbered, OK)
    leaq    (%r14, %rdx, 8), %r14
    movsd   0(%r11, %r14, 8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   0(%r10, %rdx, 8), %xmm0
    movsd   %xmm0, 0(%r10, %rdx, 8)
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .L1_j2
.L1_kn:
    incq    %rsi
    jmp     .L1_k
.L1_ie:
    incq    %ebp
    jmp     .L1_i
.L1_done:

    # ===== Phase 2: F = C * D =====
    # F (nj x nl) = C (nj x nm) * D (nm x nl)
    # i < nj, j < nl, k < nm
    movq    16(%rsp), %r15     # r15 = nj (rows of F/C)
    movq    32(%rsp), %rax     # rax = nl (cols of F/D)
    movq    40(%rsp), %rcx     # rcx = nm (k dim)
    movq    88(%rsp), %r10     # r10 = F
    movq    96(%rsp), %r12     # r12 = C
    movq    104(%rsp), %r13    # r13 = D
    # r11 is B, don't need it.
    # r14 is G, don't need it.
    # rbx is A, don't need it.

    xorl    %ebp, %ebp         # i
.L2_i:
    cmpl    %r15d, %ebp
    jge     .L2_done

    # F_row = F + i * nl
    imull   %eax, %ebp, %r14   # r14 = i * nl (scratch)
    leaq    (%r10, %r14, 8), %r14 # r14 = F + i*nl (using r14 as F_row ptr)
    # C_row = C + i * nm
    imull   %ecx, %ebp, %r11   # r11 = i * nm (scratch, clobbers B ptr, OK)
    leaq    (%r12, %r11, 8), %r11 # r11 = C + i*nm

    # Zero F_row
    xorl    %esi, %esi
.L2_zero:
    cmpl    %eax, %esi
    jge     .L2_zd
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r14, %rsi, 8)
    incq    %rsi
    jmp     .L2_zero
.L2_zd:

    xorl    %esi, %esi         # k
.L2_k:
    cmpl    %ecx, %esi
    jge     .L2_ie

    # Load C[i][k]
    movsd   0(%r11, %rsi, 8), %xmm0

    xorl    %edx, %edx         # j
.L2_j:
    cmpl    %eax, %edx
    jge     .L2_kn

    # Load D[k][j]
    # D is nm x nl. Index = k * nl + j.
    # k = esi. nl = rax. j = edx.
    imull   %eax, %esi, %rbx   # rbx = k * nl (scratch, clobbers A ptr, OK)
    leaq    (%rbx, %rdx, 8), %rbx
    movsd   0(%r13, %rbx, 8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   0(%r14, %rdx, 8), %xmm0
    movsd   %xmm0, 0(%r14, %rdx, 8)
    incq    %rdx
    jmp     .L2_jn
.L2_jn:
    # fix label
    cmpq    %rax, %rdx
    jl      .L2_j
.L2_kn:
    incq    %rsi
    jmp     .L2_k
.L2_ie:
    incq    %ebp
    jmp     .L2_i
.L2_done:

    # ===== Phase 3: G = E * F =====
    # G (ni x nl) = E (ni x nj) * F (nj x nl)
    # i < ni, j < nl, k < nj
    movq    8(%rsp), %r15      # r15 = ni
    movq    32(%rsp), %rax     # rax = nl
    movq    16(%rsp), %rcx     # rcx = nj
    movq    48(%rsp), %r9      # r9 = E
    movq    88(%rsp), %r10     # r10 = F
    movq    112(%rsp), %r14    # r14 = G

    xorl    %ebp, %ebp         # i
.L3_i:
    cmpl    %r15d, %ebp
    jge     .L3_done

    # G_row = G + i * nl
    imull   %eax, %ebp, %r11   # r11 = i * nl (scratch)
    leaq    (%r14, %r11, 8), %r11 # r11 = G + i*nl (using r11 as G_row ptr)
    # E_row = E + i * nj
    imull   %ecx, %ebp, %r10   # r10 = i * nj (scratch, clobbers F ptr temporarily? No, need F ptr later)
    # Wait, r10 is F ptr. I should not clobber it before I use it in inner loop.
    # Let's use r12 for E_row index calc.
    imull   %ecx, %ebp, %r12   # r12 = i * nj
    leaq    (%r9, %r12, 8), %r12 # r12 = E + i*nj

    # Zero G_row
    xorl    %esi, %esi
.L3_zero:
    cmpl    %eax, %esi
    jge     .L3_zd
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r11, %rsi, 8)
    incq    %rsi
    jmp     .L3_zero
.L3_zd:

    xorl    %esi, %esi         # k
.L3_k:
    cmpl    %ecx, %esi
    jge     .L3_ie

    # Load E[i][k]
    movsd   0(%r12, %rsi, 8), %xmm0

    xorl    %edx, %edx         # j
.L3_j:
    cmpl    %eax, %edx
    jge     .L3_kn

    # Load F[k][j]
    # F is nj x nl. Index = k * nl + j.
    # k = esi. nl = rax. j = edx.
    # F ptr is in r10.
    imull   %eax, %esi, %rbx   # rbx = k * nl (scratch)
    leaq    (%rbx, %rdx, 8), %rbx
    movsd   0(%r10, %rbx, 8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   0(%r11, %rdx, 8), %xmm0
    movsd   %xmm0, 0(%r11, %rdx, 8)
    incq    %rdx
    jmp     .L3_jn
.L3_jn:
    cmpq    %rax, %rdx
    jl      .L3_j
.L3_kn:
    incq    %rsi
    jmp     .L3_k
.L3_ie:
    incq    %ebp
    jmp     .L3_i
.L3_done:

    addq    $16, %rsp
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
.size mm3, .-mm3
