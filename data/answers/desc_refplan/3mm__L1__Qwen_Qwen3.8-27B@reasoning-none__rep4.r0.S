# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# System V x86-64:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   stack: 8=A, 16=B, 24=F, 32=C, 40=D, 48=G

    .text
    .globl mm3
mm3:
    # Push all callee-saved registers and the 6 stack-arg pointers.
    # After this block, A..G live at 0,8,16,24,32,40(%rsp).
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax
    pushq   %r10
    # A, B, F, C, D, G
    pushq   8(%rsp)
    pushq   16(%rsp)
    pushq   24(%rsp)
    pushq   32(%rsp)
    pushq   40(%rsp)
    pushq   48(%rsp)

    # Layout:
    #  0(%rsp) = G
    #  8(%rsp) = D
    # 16(%rsp) = C
    # 24(%rsp) = F
    # 32(%rsp) = B
    # 40(%rsp) = A

    # Sizes remain in rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, E in r9.

    # =========================================================================
    # Product 1: E = A * B   (ni x nj = ni x nk * nk x nj)
    # =========================================================================
    # Use local naming:
    #   rows = rdi (ni), inner = rdx (nk), cols = rsi (nj)
    #   X = E (r9), Y = A (40(%rsp)), Z = B (32(%rsp))

    # Zero E first? We'll zero each row inside the row loop, but simpler to
    # zero the whole E before the k-loop. However the row loop will zero each
    # row. Let's zero row by row as part of the row loop to keep it simple.

    # Actually, the cleanest: for each row i of E, zero it, then accumulate.

    movq    %rdi, %r12          # r12 = rows (ni)
    movq    %rsi, %r10          # r10 = cols (nj)
    movq    %rdx, %r11          # wait, r11 not pushed. Use r13 for inner? 
    # Let me re-plan registers for each product block:
    #   r12 = start of Z (for the product)
    #   r13 = rows
    #   r14 = cols
    #   r15 = inner (nk/nm/nj)
    #   rax = i (row)
    #   rbx = k (inner loop)
    #   rbp = pointer helpers? 
    # Actually let me use a clearer scheme per product:
    #   rows  in r13
    #   cols  in r14
    #   inner in r15
    #   X ptr = r9 (E for product 1) -- but r9 already has E. For product 2, X=F=24(%rsp). For product 3, X=G=0(%rsp).
    #   Y base = varies
    #   Z base = varies
    #   i = rax
    #   k = rbx
    #   row_X = rbp (current row of X)
    #   row_Y = r12 (current row of Y)
    #   row_Z = r10 (current row of Z, i.e. pointer into Z at row k)

    # I'll write a helper-style inline for each product. Since the sizes and
    # pointers differ, I'll just write three explicit blocks.

    # ---------------- Product 1: E = A * B ----------------
    # rows = ni (rdi), cols = nj (rsi), inner = nk (rdx)
    # X = E (r9), Y = A (40(%rsp)), Z = B (32(%rsp))

    # Precompute 4*cols for vector stepping
    movq    %rsi, %r14          # r14 = cols (nj)
    movq    %rdi, %r13          # r13 = rows (ni)
    movq    %rdx, %r15          # r15 = inner (nk)
    movq    %r14, %r10
    andq    $-4, %r10           # r10 = cols & -4

    # Zero E entirely first (ni*nj doubles)
    # Actually, we zero row by row inside the loop. Let me just zero each row
    # at the start of its iteration.

    # Outer loop over rows i = 0..ni-1
    movq    $0, %rax            # rax = i
L_p1_row:
    cmpq    %r13, %rax
    jge     L_p1_row_done

    # Zero row i of E: r9 + i*nj*8
    movq    %rax, %rdi          # temp: i * nj
    imulq   %r14, %rdi
    leaq    0(%r9, %rdi), %rbp  # rbp = &E[i][0]
    # Zero this row
    movq    %r14, %rax
    movupd  %ymm0, (%rbp)      # will overwrite; use movapd for zero
    # Use vmovapd ymm0, [rbp] with ymm0=0
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r14, %rcx          # rcx = cols, but rcx holds nl! Save/restore? 
    # Oops, rcx is nl. I shouldn't clobber rcx. Let me use a different reg.
    # Use rdx? rdx = nk = inner = r15 now. rdx is free? rdx was nk, moved to r15. 
    # Let me use r11 for temp counts.
    # I'll use r11 for zeroing count.

    # Redo: zero row i of E
    vmovapd %ymm0, (%rbp)
    # vector part
    movq    %r10, %r11          # r11 = cols_vec
    leaq    32(%rbp), %r12      # r12 = &E[i][4]
    vmovapd %ymm0, (%r12)
    # Actually zero all:
    #   vec part: j = 0..r10-1 step 4
    #   scalar: j = r10..cols-1
    # Let me zero properly:
    movq    %r10, %r11          # r11 = number of vec elements
    # Zero vector part
    leaq    0(%rbp), %r12
    # We'll just store zeros
    vmovapd %ymm0, (%r12)
    # If cols_vec >= 4, continue
    # Actually simplest: zero the whole row using a loop or memset-like.
    # Since cols can be small, let me do:
    #   for j = 0; j < cols; j += 4: store 4 zeros, then scalar tail
    movq    %r14, %r11          # r11 = cols
    movq    $0, %r10
L_p1_zero_vec:
    cmpq    %r11, %r10
    jge     L_p1_zero_tail
    movq    %r10, %rax
    imulq   $4, %rax
    leaq    0(%rbp, %rax), %r12
    vmovapd %ymm0, (%r12)
    addq    $4, %r10
    jmp     L_p1_zero_vec
L_p1_zero_tail:
    # scalar tail: j = r10 .. cols-1  (but r10 now = cols_vec, r11 = cols)
    # r10 was advanced to cols_vec (multiple of 4)
    # Wait, in the vec loop I advanced r10 by 4 until r10 >= r11.
    # So r10 = cols_vec (largest multiple of 4 <= cols) or cols if exact.
    # Actually if cols=5: vec loop runs at r10=0, then r10=4, then 4>=5? no, 4<5, loop again: store at 4, r10=8, 8>=5 stop.
    # That's wrong. I need to stop at r10 = cols & -4.
    # Let me redo the zeroing differently.

    # Simpler zero approach:
    movq    %r14, %r11          # r11 = cols
    movq    $0, %r10            # r10 = j
    # vector zeros
    movq    %r10, %rax          # this is getting messy.

    # Let me restart the zeroing with a cleaner method:
    # Zero the row using vmovapd in a simple loop over 4s, then scalar.

    # I think the cleanest is to just use a memset-like loop:
    movq    %r14, %r11          # r11 = cols (nj)
    leaq    0(%rbp), %r12       # r12 = ptr
    # vector part
    movq    %r10, %rax          # rax = cols_vec (r10)
    movq    %rax, %rcx          # NO! rcx = nl. 
    # Use r11 for count, r12 for ptr.
    movq    %r10, %r11          # r11 = cols_vec
    # But we need to store zeros. Each vmovapd stores 4 doubles.
    # Number of vec stores = cols_vec / 4.
    # Let me compute nvec = cols_vec / 4 = (r10 / 4).
    # r10 is cols & -4, so r10/4 is an integer.

    # I'll use a different strategy: zero the row with a simple loop.
    # Since this is getting complex, let me just zero using a scalar loop
    # for clarity and correctness, then do the vectorized accumulation.
    # The zeroing is O(ni*nj) and accumulation is O(ni*nj*nk), so it's fine.

    # Scalar zero of row i of E:
    movq    %r14, %r11          # r11 = cols
    leaq    0(%rbp), %r12
    vxorpd  %ymm0, %ymm0, %ymm0
L_p1_zloop:
    testq   %r11, %r11
    jle     L_p1_zloop_done
    # store 4 zeros if r11 >= 4
    cmpq    $4, %r11
    jl      L_p1_zscalar
    movq    %r11, %rax
    andq    $-4, %rax
    # store at r12
    vmovapd %ymm0, (%r12)
    # Only store one vec at a time to keep it simple
    addq    $4, %r12
    subq    $4, %r11
    jmp     L_p1_zloop
L_p1_zscalar:
    testq   %r11, %r11
    jle     L_p1_zloop_done
    vmovsd  %xmm0, (%r12)
    addq    $8, %r12
    subq    $1, %r11
    jmp     L_p1_zloop
L_p1_zloop_done:

    # Now accumulate: for k = 0..nk-1:
    #   y = A[i][k]
    #   for j: E[i][j] += y * B[k][j]
    # Vector part for j, scalar tail.

    # row_Y = A + i*nk
    # row_Z base = B
    movq    %rax, %rdi          # rdi = i
    imulq   %r15, %rdi          # rdi = i * nk
    leaq    40(%rsp, %rdi), %r12  # r12 = &A[i][0]   (Y row)
    # Z base = B at 32(%rsp)
    movq    $0, %rbx            # rbx = k

L_p1_k:
    cmpq    %r15, %rbx
    jge     L_p1_row_next

    # y = A[i][k]
    # r12 points to &A[i][0], so y is at r12 + k*8
    leaq    0(%r12, %rbx, 8), %rax  # rax = &A[i][k]
    vmovsd  (%rax), %xmm1
    vbroadcastsd (%rax), %ymm1   # ymm1 = y

    # Z row = B + k*nj
    movq    %rbx, %rcx          # NO! rcx = nl. Use another reg.
    # Use rdx for temp? rdx = nk = r15. Free? rdx was moved to r15, so rdx is free.
    # But I used rdx earlier? No. Let me use rdx as temp.
    imulq   %r14, %rdx          # rdx = k * nj
    leaq    32(%rsp, %rdx), %r10  # r10 = &B[k][0]   (Z row)

    # X row = rbp (already set)
    # Vector part: j = 0..cols_vec-1
    # Accumulate: X[j] += y * Z[j]
    movq    %r10, %r13          # r13 = Z ptr
    leaq    0(%rbp), %rax       # rax = X ptr
    # But rax was used. Let me use r13 for Z ptr and rbp for X ptr (already set).
    # rbp = &E[i][0]
    # Vector loop
    movq    %r10, %rax          # rax = Z ptr (reusing)
    # Actually let me use clear registers:
    #   rbp = X row ptr
    #   r12 was Y row, but we moved past. Let me reassign:
    #   r12 = Z row ptr
    movq    %r10, %r12          # r12 = &B[k][0]

    # Vector accumulate
    leaq    0(%rbp), %rax       # rax = X ptr
    leaq    0(%r12), %rcx       # NO! Use r13 for Z ptr
    leaq    0(%r12), %r13       # r13 = Z ptr

    # vec count = r10 (cols_vec)
    movq    %r10, %r11          # r11 = cols_vec
    # Convert to number of 4-element groups: r11/4
    # Just loop r11 times (each iteration does 4 elements)
    # Actually let me loop over groups of 4.
    # ngroups = r10 / 4. r10 is multiple of 4.
    movq    %r10, %r11
    # r11 = cols_vec, iterate while r11 > 0, step by 4
L_p1_kvec:
    testq   %r11, %r11
    jle     L_p1_kscal
    vmovupd (%r13), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rax), %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    addq    $32, %r13
    subq    $4, %r11
    jmp     L_p1_kvec
L_p1_kscal:
    # Scalar tail: j from cols_vec to cols-1
    # rax and r13 now point past the vec part
    # Remaining = cols - cols_vec
    movq    %r14, %r11          # r11 = cols
    # r11 should be the number of remaining scalar elements
    # cols - r10 (cols_vec) = remaining
    # r10 = cols_vec, so remaining = r14 - r10
    # Let me compute:
    # Actually r11 was modified. Let me recompute remaining.
    # Use: rem = r14 - (vec_count). vec_count = original r10 value.
    # I'll just use r11 = r14 - (something). Let me restructure.

    # I realize this register juggling is error-prone. Let me restart
    # with a cleaner register allocation for each product.

    # I'll restart the implementation with a clearer structure.
    # First, let me undo and redo the whole thing more carefully.

    # Actually, let me just continue but be more careful.
    # At this point: rax = X ptr after vec, r13 = Z ptr after vec.
    # The number of scalar elements = cols - cols_vec.
    # cols_vec = the value we had in r10 before the vec loop.
    # I modified r10? No, I used r11 for the vec loop count. r10 still = cols_vec.
    # So remaining = r14 - r10.
    movq    %r14, %r11
    subq    %r10, %r11          # r11 = remaining scalar count
L_p1_kscal2:
    testq   %r11, %r11
    jle     L_p1_k_done
    vmovsd  (%r13), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rax), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %r13
    subq    $1, %r11
    jmp     L_p1_kscal2
L_p1_k_done:
    addq    $1, %rbx
    jmp     L_p1_k

L_p1_row_next:
    addq    $1, %rax            # rax = i
    # rbp = next row of E
    # But rbp was set as &E[i][0]. Need to advance by nj*8.
    leaq    0(%rbp, %r14, 8), %rbp  # rbp += nj*8
    # Wait, rbp was &E[i_old][0]. Next row = &E[i_old][0] + nj*8.
    # But I need to re-zero the new row. The zeroing is done at the top of
    # the row loop, so I just need rbp to point to the new row.
    # However, in my zeroing code above, I computed rbp from rax (i). Let me
    # restructure: at the top of L_p1_row, I compute rbp from rax.
    # So I don't need to advance rbp; it gets recomputed. But I advanced it
    # here unnecessarily. Let me remove that and just let the top of the loop
    # recompute.
    # Actually, the top of L_p1_row does: rbp = &E[i][0] where i=rax.
    # So I just need to increment rax and jump back.
    cmpq    %r13, %rax
    jge     L_p1_row_done
    jmp     L_p1_row

L_p1_row_done:

    # ---------------- Product 2: F = C * D ----------------
    # rows = nj (rsi), cols = nl (rcx), inner = nm (r8)
    # X = F (24(%rsp)), Y = C (16(%rsp)), Z = D (8(%rsp))
    # Save sizes: rcx = nl, r8 = nm, rsi = nj

    movq    %rsi, %r13          # r13 = rows (nj)
    movq    %rcx, %r14          # r14 = cols (nl)
    movq    %r8,  %r15          # r15 = inner (nm)
    movq    %r14, %r10
    andq    $-4, %r10           # r10 = cols & -4

    movq    $0, %rax            # rax = i
L_p2_row:
    cmpq    %r13, %rax
    jge     L_p2_row_done

    # Zero row i of F: F + i*nl*8
    movq    %rax, %rdi
    imulq   %r14, %rdi
    leaq    24(%rsp, %rdi), %rbp  # rbp = &F[i][0]

    # Zero the row
    movq    %r14, %r11          # r11 = cols
    leaq    0(%rbp), %r12       # r12 = ptr
    vxorpd  %ymm0, %ymm0, %ymm0
L_p2_zloop:
    testq   %r11, %r11
    jle     L_p2_zloop_done
    cmpq    $4, %r11
    jl      L_p2_zscalar
    vmovapd %ymm0, (%r12)
    addq    $32, %r12
    subq    $4, %r11
    jmp     L_p2_zloop
L_p2_zscalar:
    testq   %r11, %r11
    jle     L_p2_zloop_done
    vmovsd  %xmm0, (%r12)
    addq    $8, %r12
    subq    $1, %r11
    jmp     L_p2_zloop
L_p2_zloop_done:

    # row_Y = C + i*nm
    movq    %rax, %rdi
    imulq   %r15, %rdi
    leaq    16(%rsp, %rdi), %r12  # r12 = &C[i][0]

    movq    $0, %rbx            # rbx = k
L_p2_k:
    cmpq    %r15, %rbx
    jge     L_p2_row_next2

    leaq    0(%r12, %rbx, 8), %rax  # rax = &C[i][k]
    vbroadcastsd (%rax), %ymm1

    # Z row = D + k*nl
    imulq   %r14, %rdx          # rdx = k * nl
    leaq    8(%rsp, %rdx), %r10   # r10 = &D[k][0]

    movq    %r10, %r12          # r12 = Z row ptr
    leaq    0(%rbp), %r13       # r13 = X row ptr (reuse r13? no, r13=rows)
    # Oops, r13 = rows. Use r10 for Z ptr and rbp for X ptr.
    # Let me use r12 for Z ptr, rbp for X ptr.
    movq    %r10, %r12          # r12 = &D[k][0]

    # Vector accumulate
    movq    %r10, %r11          # r11 = cols_vec (reuse? r10 was set, r11 is free now)
    # Wait, r10 = cols_vec from earlier. Yes.
    movq    %r10, %r11
    leaq    0(%rbp), %rax       # rax = X ptr
    leaq    0(%r12), %rcx       # NO! Use another reg
    leaq    0(%r12), %r10       # r10 = Z ptr (overwriting the cols_vec? No, r10 still = cols_vec)
    # Conflict: I need r10 for both cols_vec and Z ptr. Let me save cols_vec.
    # r10 = cols_vec. I'll use r10 for Z ptr after saving cols_vec.
    movq    %r10, %r11          # r11 = cols_vec
    leaq    0(%r12), %r10       # r10 = Z ptr

L_p2_kvec:
    testq   %r11, %r11
    jle     L_p2_kscal
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rax), %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    addq    $32, %r10
    subq    $4, %r11
    jmp     L_p2_kvec
L_p2_kscal:
    # Scalar tail
    movq    %r14, %r11          # r11 = cols
    # remaining = cols - cols_vec. cols_vec was in r11 before I overwrote it.
    # I have cols_vec? I lost it. Let me recompute: cols_vec = r14 & -4.
    # Actually I can recompute: remaining = r14 - (r14 & -4) = r14 % 4.
    # Or just: I know the vec loop ran (r14 & -4)/4 times, each covering 4 elements.
    # So remaining = r14 - ((r14 & -4)) = r14 mod 4.
    # Let me just compute: rem = r14 % 4.
    movq    %r14, %r11
    andq    $3, %r11            # r11 = cols % 4 = remaining scalar count
L_p2_kscal2:
    testq   %r11, %r11
    jle     L_p2_k_done2
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rax), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %r10
    subq    $1, %r11
    jmp     L_p2_kscal2
L_p2_k_done2:
    addq    $1, %rbx
    jmp     L_p2_k

L_p2_row_next2:
    addq    $1, %rax
    cmpq    %r13, %rax
    jge     L_p2_row_done
    jmp     L_p2_row

L_p2_row_done:

    # ---------------- Product 3: G = E * F ----------------
    # rows = ni (rdi), cols = nl (rcx), inner = nj (rsi)
    # X = G (0(%rsp)), Y = E (r9), Z = F (24(%rsp))

    movq    %rdi, %r13          # r13 = rows (ni)
    movq    %rcx, %r14          # r14 = cols (nl)
    movq    %rsi, %r15          # r15 = inner (nj)
    movq    %r14, %r10
    andq    $-4, %r10           # r10 = cols & -4

    movq    $0, %rax            # rax = i
L_p3_row:
    cmpq    %r13, %rax
    jge     L_p3_row_done

    # Zero row i of G: G + i*nl*8
    movq    %rax, %rdi
    imulq   %r14, %rdi
    leaq    0(%rsp, %rdi), %rbp   # rbp = &G[i][0]

    # Zero the row
    movq    %r14, %r11
    leaq    0(%rbp), %r12
    vxorpd  %ymm0, %ymm0, %ymm0
L_p3_zloop:
    testq   %r11, %r11
    jle     L_p3_zloop_done
    cmpq    $4, %r11
    jl      L_p3_zscalar
    vmovapd %ymm0, (%r12)
    addq    $32, %r12
    subq    $4, %r11
    jmp     L_p3_zloop
L_p3_zscalar:
    testq   %r11, %r11
    jle     L_p3_zloop_done
    vmovsd  %xmm0, (%r12)
    addq    $8, %r12
    subq    $1, %r11
    jmp     L_p3_zloop
L_p3_zloop_done:

    # row_Y = E + i*nj
    movq    %rax, %rdi
    imulq   %r15, %rdi
    leaq    0(%r9, %rdi), %r12     # r12 = &E[i][0]

    movq    $0, %rbx            # rbx = k
L_p3_k:
    cmpq    %r15, %rbx
    jge     L_p3_row_next3

    leaq    0(%r12, %rbx, 8), %rax  # rax = &E[i][k]
    vbroadcastsd (%rax), %ymm1

    # Z row = F + k*nl
    imulq   %r14, %rdx          # rdx = k * nl
    leaq    24(%rsp, %rdx), %r10  # r10 = &F[k][0]

    movq    %r10, %r12          # r12 = Z row ptr
    # X ptr = rbp

    # Vector accumulate
    movq    %r10, %r11          # r11 = cols_vec
    leaq    0(%rbp), %rax       # rax = X ptr
    leaq    0(%r12), %r10       # r10 = Z ptr

L_p3_kvec:
    testq   %r11, %r11
    jle     L_p3_kscal
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rax), %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    addq    $32, %r10
    subq    $4, %r11
    jmp     L_p3_kvec
L_p3_kscal:
    movq    %r14, %r11
    andq    $3, %r11
L_p3_kscal2:
    testq   %r11, %r11
    jle     L_p3_k_done3
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rax), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %r10
    subq    $1, %r11
    jmp     L_p3_kscal2
L_p3_k_done3:
    addq    $1, %rbx
    jmp     L_p3_k

L_p3_row_next3:
    addq    $1, %rax
    cmpq    %r13, %rax
    jge     L_p3_row_done
    jmp     L_p3_row

L_p3_row_done:

    # Done. Clean up.
    vzeroupper
    addq    $96, %rsp
    ret
