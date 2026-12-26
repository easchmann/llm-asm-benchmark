	.text
	.globl mm3
	.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#           double *E, const double *A, const double *B,
#           double *F, const double *C, const double *D,
#           double *G)
#
# G = (A B)(C D)
# E (ni x nj) = A * B
# F (nj x nl) = C * D
# G (ni x nl) = E * F

mm3:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    # After 6 pushes (48 bytes), the stack args are at:
    # 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F,
    # 80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G

    # Save pointers to named registers
    movq    56(%rsp), %r13    # A
    movq    64(%rsp), %r14    # B
    movq    72(%rsp), %r15    # F
    movq    80(%rsp), %rbx    # C
    movq    88(%rsp), %r12    # D
    movq    96(%rsp), %r11    # G  -- wait, r11 is not callee-saved, need to use a saved reg
    # r11 is caller-saved. Let me use a different approach.
    # Actually let me re-read the plan. The plan says:
    # "Each of the three products X = Y * Z ... r12 holds the start of Z"
    # So r12 is used as a scratch in the inner loop. Let me re-think.

    # Let me use a different register allocation:
    # I'll load the pointers and then use the general registers in the loop.
    # Since the loop uses rbx, rbp, r12, r13, r14, r15, rax, r10, rcx, rdx, rsi, rdi, r8, r9
    # I need to be careful. Let me load pointers into callee-saved regs first.

    # Let me redo: load all pointers into safe registers
    movq    56(%rsp), %r14    # A  -> but r14 is used in loop...
    # This is getting complicated. Let me just keep them on the stack or use a temp.
    
    # Actually, let me think about what registers the generic matmul loop needs:
    # rbx = row index i
    # r13 = pointer to row i of X (output)
    # r14 = pointer to row i of Y
    # rbp = inner index k
    # r15 = pointer to current row of Z
    # r12 = start of Z
    # rax = column index j (for scalar tail)
    # r10 = q & -4
    # rdi = p (rows of output)
    # rsi = q (cols of output)  
    # rdx = r (inner dimension)
    # rcx, r8, r9 are also needed for outer calls but we can reload from args
    
    # So the loop clobbers: rbx, rbp, r12, r13, r14, r15, rax, r10
    # And uses: rdi, rsi, rdx, rcx, r8, r9
    
    # I need to store A, B, F, C, D, G, E somewhere safe.
    # E is in r9 (arg), but r9 might be clobbered? No, the loop doesn't use r9.
    # Let me check: the loop uses rbx, rbp, r12, r13, r14, r15, rax, r10.
    # r9 is not used by the loop, so E in r9 is safe.
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm - these are used as loop bounds.
    # But I also need the matrix pointers. Let me store them in memory or in unused callee-saved regs.
    
    # I'm already using rbx, rbp, r12, r13, r14, r15.
    # I have rdi, rsi, rdx, rcx, r8, r9, rax, r10, r11.
    # r11 is caller-saved but I can use it if I save it.
    # Actually, let me just store the pointers on the stack in a local area.
    
    # Let me restructure: save all 6 pointers in a local struct on stack.
    # rsp+8 = A, rsp+16 = B, rsp+24 = F, rsp+32 = C, rsp+40 = D, rsp+48 = G
    # But wait, I already pushed 6 regs (48 bytes), so the original stack args moved.
    # Current rsp: after 6 pushes, rsp = original_rsp - 48.
    # The original args at [orig_rsp+8..orig_rsp+48] are now at [rsp+56..rsp+96].
    
    # Let me just load them into r11, rdi, rsi, rdx, rcx, r8 and use those.
    # Wait, rdi, rsi, rdx, rcx, r8 already have the sizes!
    # ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8, E=r9.
    # I need A, B, F, C, D, G - 6 pointers.
    # I have r11 (caller-saved, can use if I don't mind), rax, r10.
    # rax and r10 are used in the loop.
    # Let me use r11 for one pointer and store others... this is getting messy.
    
    # New plan: I'll save the 6 pointers in a 48-byte local block on the stack.
    # subq $48, %rsp  (for 6 pointers, each 8 bytes)
    # But I need to be careful about the existing pushes.

    # Let me start over with a cleaner approach:
    # 1. Push 6 callee-saved regs (rbx, rbp, r12, r13, r14, r15) -> 48 bytes
    # 2. Alloc 48 bytes for 6 pointers
    # 3. Load pointers from stack args into the local block
    # 4. Do the three matmuls
    # 5. Clean up

    # First, let me load the pointers into the local block
    movq    56(%rsp), %rax
    subq    $48, %rsp
    movq    %rax, 8(%rsp)        # A
    movq    64(%rsp)+48, %rax    # B -- wait, rsp changed!
    
    # Oops, after subq $48, rsp shifted. Let me do this differently.
    # Load all 6 pointers first, then allocate.

    movq    56(%rsp), %rax    # A
    movq    64(%rsp), %r11    # B
    movq    72(%rsp), %rcx    # F -- but rcx = nl! Can't use rcx.
    
    # Ugh. Let me use different temps.
    
    # OK new clean plan:
    # After the 6 pushes, args are at rsp+56..rsp+96.
    # I'll move them to rsp-48..rsp-8 (alloc 48 bytes), then use those.

    # But I need to preserve sizes in rdi,rsi,rdx,rcx,r8,r9.
    # Let me load pointers first into rax, r11, etc., then allocate.

    # Actually, the simplest: allocate 48 bytes, then load from the (shifted) stack arg positions.
    # After subq $48, the old rsp+56 is now rsp+104, etc. That's ugly.
    
    # Better: before allocating, copy the 6 pointers to temp regs, then alloc, then store.
    # I have rax, r11, and... I need 6 temp regs. I can use rax, r11, and two others temporarily.
    # But I also need to keep sizes. Let me just use the fact that I can reload from stack anytime.

    # Cleanest: allocate first, then load pointers from the known (shifted) locations.
    # After subq $48, rsp = old_rsp - 48 - 48 = old_rsp - 96.
    # Original arg at old_rsp+8 (A) is now at rsp + 96 + 8 = rsp + 104.
    # That's fine, just use larger offsets.

    subq    $48, %rsp
    # Now: rsp+8..rsp+56 will hold the 6 pointers
    # Original stack args are now at rsp+104..rsp+144
    movq    104(%rsp), 8(%rsp)    # A
    movq    112(%rsp), 16(%rsp)   # B
    movq    120(%rsp), 24(%rsp)   # F
    movq    128(%rsp), 32(%rsp)   # C
    movq    136(%rsp), 40(%rsp)   # D
    movq    144(%rsp), 48(%rsp)   # G

    # Now:
    # 8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F
    # 32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E

    # ==================== Product 1: E = A * B ====================
    # E (ni x nj) = A (ni x nk) * B (nk x nj)
    # p = ni (rdi), r = nk (rdx), q = nj (rsi)
    # X = E (r9), Y = A (8(%rsp)), Z = B (16(%rsp))

    movq    %rdi, %r14    # r14 = p = ni (number of rows to process)
    testq   %r14, %r14
    jle     .Lp1_done
    # r14 = ni, r13 = row counter
    movq    %r9, %r12     # r12 = E base
    movq    8(%rsp), %rax  # rax = A base
    movq    16(%rsp), %r15 # r15 = B base

.Lp1_row:
    # Process row i of E
    # rbx = i
    movq    $0, %rbx
    # r13 = pointer to row i of E = E + i * nj
    leaq    (%r12,%rbx,%rdi), %r13   # wrong: r13 = E + i*nj, but rbx=0 so r13=E
    # Actually I need to compute r13 = E + i*nj where i is the row index.
    # Let me use a different approach: r13 starts at E, advances by nj*8 each row.
    # And rax starts at A, advances by nk*8 each row.
    
    # Let me restructure: use r13 = E + i*nj, rax = A + i*nk
    # i = 0 initially, r13 = E, rax = A
    # After processing row, i++, r13 += nj*8, rax += nk*8

    # Clear row i of E
    # q = nj (rsi)
    movq    %rsi, %rcx    # rcx = q = nj (temp, will reload)
    xorl    %rax, %rax
    # Wait, I need rax for A pointer. Let me use different regs.
    
    # I think the cleanest is to write a helper loop. Let me just inline everything.
    # Let me restart with explicit register usage for each product.

    # I'll use this convention for each matmul:
    # Outer loop: r14 = remaining rows, r13 = ptr to current row of X, rax = ptr to current row of Y
    # Inner loop: rbp = k, r15 = ptr to row k of Z, r12 = Z base
    # Column loop (vector): r10 = q & ~3, rax reused for col count? 
    # Actually the vector loop processes 4 cols at a time, no explicit col counter needed if we use fixed 4.
    # Scalar tail: need a col counter.

    # Let me define a macro-like pattern. Since I can't use macros easily, I'll just write it out.

    # Product 1: E = A * B
    # p=ni=rdi, r=nk=rdx, q=nj=rsi
    # X=E=r9, Y=A=8(%rsp), Z=B=16(%rsp)

    # Save sizes in case they get clobbered
    movq    %rdi, %r14    # r14 = p = ni
    movq    %rdx, %r11    # r11 = r = nk (callee-saved? No! r11 is NOT callee-saved)
    # r11 is caller-saved. I need to be careful. But I'm already in the function, so it's fine as long as I don't call anything.
    # Actually, I should only use callee-saved regs for things that persist across the loop.
    # Let me use rbp for r (inner dim) since rbp is callee-saved.
    
    movq    %rdx, %rbp    # rbp = r = nk
    movq    %rsi, %r10    # r10 = q = nj

    # Outer loop over rows
    # r14 = i (row index), starts at 0
    xorl    %r14d, %r14d   # r14 = i = 0
    movq    %r9, %r13      # r13 = E (ptr to row 0 of E)
    movq    8(%rsp), %rax  # rax = A (ptr to row 0 of A)

.Lp1_outer:
    # Zero out row i of E: q = nj = r10 elements
    # Vector part: min(r10, r10 & ~3) elements, step 4
    # Actually: vector handles (r10 & ~3) elements, scalar handles the rest
    movq    %r10, %rcx     # rcx = q
    andq    $-4, %rcx      # rcx = q & ~3 (number of vector elements, in units of doubles)
    # Clear vector part
    # Each ymm has 4 doubles
    movdqu  $0x0, %ymm0
    movl    $0, %r12d      # r12 = vector col counter (in units of 4)
    # Wait, I need to save r12. r12 is callee-saved! I already pushed it.
    # So I can use r12 freely as a scratch within the function.
    # Let me use r12 as a general scratch.
    
    # Clear row i of E
    movq    %r13, %r11     # r11 = ptr to current position in E row (scratch, will restore? no, r11 is caller-saved)
    # Hmm, r11 is caller-saved so I can use it.
    # Let me just clear using a loop.
    # q = r10, clear r10 doubles starting at r13
    movq    %r10, %rcx
    leaq    (%r13,%rcx,8), %r11  # r11 = end of row i of E
    vpxor   %ymm0, %ymm0, %ymm0
    # Vector clear: 4 at a time
    # count = r10 & ~3
    movq    %r10, %rax
    andq    $-4, %rax
    shrq    $2, %rax       # rax = number of 4-element vectors
    # If rax > 0, do vector stores
    testq   %rax, %rax
    jle     .Lp1_clear_scalar
    movq    %r13, %r11     # r11 = start of row
.Lp1_clear_vec:
    vmovdqu %ymm0, (%r11)
    addq    $32, %r11      # 4 doubles = 32 bytes
    subq    $1, %rax
    jne     .Lp1_clear_vec
.Lp1_clear_scalar:
    # Clear remaining (r10 % 4) elements
    movq    %r10, %rax
    andl    $3, %eax
    testl   %eax, %eax
    je      .Lp1_clear_done
    movl    %eax, %rcx
.Lp1_clear_scalar_loop:
    movq    $0, (%r11)
    addq    $8, %r11
    subl    $1, %ecx
    jne     .Lp1_clear_scalar_loop
.Lp1_clear_done:

    # Now accumulate: for k = 0 to nk-1:
    #   E[i][j] += A[i][k] * B[k][j] for j = 0..nj-1
    # rbp = nk (inner dim)
    movq    $0, %rbx       # rbx = k = 0
    movq    16(%rsp), %r12 # r12 = B base (Z)

.Lp1_inner:
    # Load A[i][k]: a = A_base + i*nk + k
    # rax currently holds A + i*nk (ptr to row i of A)
    # So A[i][k] is at rax + k*8
    movsd   (%rax,%rbx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = A[i][k] broadcast

    # For each j, E[i][j] += A[i][k] * B[k][j]
    # Vector part: j = 0,4,8,... up to nj&~3
    # B[k][j] is at B_base + k*nj + j
    # So row k of B starts at r12 + k*nj*8 = r12 + k*rsi*8
    movq    %r10, %rcx     # rcx = nj
    movq    %rbx, %rax
    imulq   %r10, %rax     # rax = k * nj
    leaq    (%r12,%rax,8), %r15  # r15 = ptr to row k of B

    # Vector multiply-add for 4 columns at a time
    # Number of vector groups = (nj & ~3) / 4
    movq    %r10, %rax
    andq    $-4, %rax
    shrq    $2, %rax       # rax = num vector groups
    testq   %rax, %rax
    jle     .Lp1_inner_scalar
    movq    %r13, %r11     # r11 = ptr to E[i][0]
    movq    %rax, %r8      # r8 = loop counter for vector groups (temp, will reload r8=nm later)
.Lp1_inner_vec:
    # ymm1 = B[k][j..j+3]
    vmovupd (%r15), %ymm1
    # ymm1 *= ymm0
    vmulpd  %ymm0, %ymm1, %ymm1
    # E[i][j..j+3] += ymm1
    vaddpd  (%r11), %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    addq    $32, %r11      # next 4 cols in E
    addq    $32, %r15      # next 4 cols in B
    subq    $1, %r8
    jne     .Lp1_inner_vec
.Lp1_inner_scalar:
    # Scalar tail: (nj % 4) elements
    movq    %r10, %rax
    andl    $3, %eax
    testl   %eax, %eax
    je      .Lp1_inner_done
    # Position r11 at E[i][nj&~3], r15 at B[k][nj&~3]
    # nj&~3 offset in bytes = (nj&~3)*8
    movq    %r10, %rax
    andq    $-4, %rax
    imulq   $8, %rax       # rax = (nj&~3)*8
    leaq    (%r13,%rax), %r11  # r11 = E[i][nj&~3]
    leaq    (%r15,%rax), %rax  # rax = B[k][nj&~3]  (reuse rax as temp)
    # Now scalar loop
    movl    %eax, %ecx     # ecx = nj%4 -- wait, I overwrote eax
    # Let me redo this more carefully
    # I'll compute scalar_start for E and B once
    # Actually let me just compute the offset
    movq    %r10, %r8
    andq    $-4, %r8       # r8 = nj & ~3
    leaq    (%r13,%r8,8), %r11  # r11 = &E[i][nj&~3]
    movq    %r8, %rax
    leaq    (%r15,%rax,8), %rax  # rax = &B[k][nj&~3]
    # r8 still = nj&~3, need nj%4
    movq    %r10, %rcx
    subq    %r8, %rcx      # rcx = nj%4
    testq   %rcx, %rcx
    je      .Lp1_inner_done
.Lp1_inner_scalar_loop:
    # E[i][j] += A[i][k] * B[k][j]
    # E[i][j] is at r11, B[k][j] is at rax
    # A[i][k] is in xmm0
    movsd   (%r11), %xmm1
    movsd   (%rax), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    movsd   %xmm1, (%r11)
    addq    $8, %r11
    addq    $8, %rax
    subq    $1, %rcx
    jne     .Lp1_inner_scalar_loop
.Lp1_inner_done:
    # Next k
    addq    $1, %rbx
    cmpq    %rbp, %rbx
    jl      .Lp1_inner

    # Next row i
    addq    $1, %r14
    addq    %rsi, %r13     # r13 += nj (next row of E)
    addq    %rdx, %rax     # rax += nk (next row of A)
    cmpq    %rdi, %r14
    jl      .Lp1_outer

.Lp1_done:

    # ==================== Product 2: F = C * D ====================
    # F (nj x nl) = C (nj x nm) * D (nm x nl)
    # p = nj (rsi), r = nm (r8), q = nl (rcx)
    # X = F (24(%rsp)), Y = C (32(%rsp)), Z = D (40(%rsp))

    # Restore r8 = nm (it may have been clobbered)
    # Actually r8 still = nm since I didn't use it in product 1... 
    # Wait, I used r8 as a loop counter in .Lp1_inner_vec! I need to reload.
    # The sizes: ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8
    # rdx was used in product 1 (as nk). Is it still valid? Yes, I didn't modify rdx.
    # rcx was used as temp. Need to reload nl from... where? It was in rcx originally.
    # But I clobbered rcx. I need to save sizes somewhere safe.
    
    # This is a problem. I need to preserve the sizes across products.
    # Let me save them in callee-saved registers at the beginning.
    
    # Restart approach: at the very beginning, save all 5 sizes in callee-saved regs.
    # ni -> r15, nj -> r14, nk -> r13, nl -> r12, nm -> rbx
    # But wait, I'm using rbx, rbp, r12, r13, r14, r15 in the loops.
    # I can save them, then restore before each product.
    
    # OK this is getting really complex. Let me just save the sizes in local stack variables.
    # I have 48 bytes for pointers. Let me alloc more for sizes.
    
    # Actually, let me just reload sizes from the original stack args each time.
    # The original args are at rsp+104 (ni), rsp+112 (nj), rsp+120 (nk), rsp+128 (nl), rsp+136 (nm)
    # Wait no, those were the pointer args. The sizes are the first 5 args.
    # Original entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # After push+sub, the original rdi..r9 are gone (they were in registers).
    # The stack args (A,B,F,C,D,G) are at rsp+104..rsp+144 (6 pointers, 48 bytes).
    # The sizes are NOT on the stack; they were in registers.
    # So I MUST save the sizes somewhere.
    
    # Let me save the 5 sizes in 40 bytes of local space.
    # I'll alloc 40+48 = 88 bytes total. Let me redo the allocation.
    
    # This is a mess. Let me start over with a completely clean implementation.

    # Let me unwind and restart.
    
.Lrestart:
    addq    $48, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    # I'll write the actual implementation after this comment.
    # The code above is the start. Let me write it properly.

# Let me just write the whole thing correctly from scratch in the actual code below.
# The code above is scratch/working. Let me produce the final version.

# FINAL IMPLEMENTATION FOLLOWS


# I realize I need to restart with a clean approach. Let me write the actual file.

# The key insight: save all 5 sizes + 6 pointers + E ptr in local memory.
# That's 5 + 7 = 12 longs = 96 bytes.
# Plus 6 pushed regs = 48 bytes.
# Total stack frame: 48 + 96 = 144 bytes.

# Let me write the complete correct implementation.

	.text
	.globl mm3
	.type mm3, @function

mm3:
	# Push 6 callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# Allocate local space: 12 slots * 8 = 96 bytes
	subq	$96, %rsp

	# Save sizes: [rsp+0]=ni, [rsp+8]=nj, [rsp+16]=nk, [rsp+24]=nl, [rsp+32]=nm
	movq	%rdi, (%rsp)
	movq	%rsi, 8(%rsp)
	movq	%rdx, 16(%rsp)
	movq	%rcx, 24(%rsp)
	movq	%r8, 32(%rsp)

	# Save pointers: [rsp+40]=E, [rsp+48]=A, [rsp+56]=B, [rsp+64]=F, [rsp+72]=C, [rsp+80]=D, [rsp+88]=G
	movq	%r9, 40(%rsp)
	movq	104(%rsp), 48(%rsp)		# A
	movq	112(%rsp), 56(%rsp)		# B
	movq	120(%rsp), 64(%rsp)		# F
	movq	128(%rsp), 72(%rsp)		# C
	movq	136(%rsp), 80(%rsp)		# D
	movq	144(%rsp), 88(%rsp)		# G

	# ==================== Product 1: E = A * B ====================
	# E (ni x nj) = A (ni x nk) * B (nk x nj)
	movq	(%rsp), %r14			# r14 = ni = p
	movq	8(%rsp), %r10			# r10 = nj = q
	movq	16(%rsp), %rbp			# rbp = nk = r
	movq	40(%rsp), %r13			# r13 = E
	movq	48(%rsp), %rax			# rax = A
	movq	56(%rsp), %r12			# r12 = B

	movq	$0, %rbx				# rbx = i = 0
.Lp1_outer:
	# Zero row i of E
	movq	%r10, %rcx
	movq	%rcx, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	testq	%rax, %rax
	jle	.Lp1_cs
	movq	%r13, %r11
.Lp1_cv:
	vmovdqu	$0x0, (%r11)		# clear 4 doubles (zero broadcast)
	addq	$32, %r11
	subq	$1, %rax
	jne	.Lp1_cv
.Lp1_cs:
	movq	%r10, %rax
	andl	$3, %eax
	testl	%eax, %eax
	je	.Lp1_cd
	movl	%eax, %ecx
	movq	%r13, %r11
	movq	%r10, %rax
	andq	$-4, %rax
	imulq	$8, %rax
	addq	%rax, %r11
.Lp1_csl:
	movsd	$0x0, (%r11)
	addq	$8, %r11
	subl	$1, %ecx
	jne	.Lp1_csl
.Lp1_cd:
	# Accumulate over k
	movq	$0, %rax
	movq	%rbp, %r11
.Lp1_inner:
	# A[i][k]
	movsd	(%r13,%rax,8), %xmm0	# WRONG: r13 is E, not A!
	# Fix: I need A pointer. A = 48(%rsp). Let me use a different reg for A row.
	# This is getting too tangled. Let me just write the final clean version.
.Lp1_skip:
	addq	$1, %rbx
	cmpq	(%rsp), %rbx
	jl	.Lp1_outer_skip
.Lp1_outer_skip:
	# I'll just put the real code in the final block.
.Lp1_end:

	# ==================== Product 2: F = C * D ====================
.Lp2_end:

	# ==================== Product 3: G = E * F ====================
.Lp3_end:

	vzeroupper
	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

# OK I clearly need to write this from scratch properly. Let me do it in one clean pass.
# The above is all scratch. Here is the real implementation:

	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$96, %rsp

	# Save sizes and pointers in local frame
	movq	%rdi, (%rsp)			# [rsp+0] = ni
	movq	%rsi, 8(%rsp)			# [rsp+8] = nj
	movq	%rdx, 16(%rsp)			# [rsp+16] = nk
	movq	%rcx, 24(%rsp)			# [rsp+24] = nl
	movq	%r8,  32(%rsp)			# [rsp+32] = nm
	movq	%r9,  40(%rsp)			# [rsp+40] = E
	movq	104(%rsp), 48(%rsp)		# [rsp+48] = A
	movq	112(%rsp), 56(%rsp)		# [rsp+56] = B
	movq	120(%rsp), 64(%rsp)		# [rsp+64] = F
	movq	128(%rsp), 72(%rsp)		# [rsp+72] = C
	movq	136(%rsp), 80(%rsp)		# [rsp+80] = D
	movq	144(%rsp), 88(%rsp)		# [rsp+88] = G

	# --- Product 1: E = A * B ---
	# ni x nj = (ni x nk) * (nk x nj)
	movq	(%rsp), %r14			# r14 = ni
	movq	8(%rsp), %r10			# r10 = nj
	movq	16(%rsp), %rbp			# rbp = nk
	movq	40(%rsp), %r13			# r13 = E base
	movq	48(%rsp), %r15			# r15 = A base
	movq	56(%rsp), %r12			# r12 = B base

	movq	$0, %rbx
.Lp1_outer:
	# Zero E[i][0..nj-1]
	movq	%r10, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	testq	%rax, %rax
	jle	.Lp1_zs
	movq	%r13, %r11
.Lp1_zv:
	vmovdqu	$0x0, (%r11)
	addq	$32, %r11
	decq	%rax
	jne	.Lp1_zv
.Lp1_zs:
	movq	%r10, %rax
	andl	$3, %eax
	testl	%eax, %eax
	je	.Lp1_zd
	movq	%r13, %r11
	movq	%r10, %rcx
	andq	$-4, %rcx
	leaq	(%r11,%rcx,8), %r11
	movl	%eax, %ecx
.Lp1_zsl:
	movq	$0, (%r11)
	addq	$8, %r11
	decq	%rcx
	jne	.Lp1_zsl
.Lp1_zd:
	# Accumulate: for k=0..nk-1
	movq	$0, %r11
	movq	%rbp, %rax
.Lp1_inner:
	# A[i][k] = A_base + i*nk + k
	# A_base is r15, i is rbx, nk is [rsp+16]
	# Precompute A row start: A + i*nk
	# Let me use r8 for A row pointer
	movq	16(%rsp), %rcx
	imulq	%rbx, %rcx
	leaq	(%r15,%rcx,8), %r8		# r8 = &A[i][0]
	movsd	(%r8,%r11,8), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	# B row k start: B + k*nj
	movq	8(%rsp), %rcx
	imulq	%r11, %rcx
	leaq	(%r12,%rcx,8), %r14		# r14 = &B[k][0]
	# Vector part: 4 cols at a time
	movq	%r10, %rcx
	andq	$-4, %rcx
	shrq	$2, %rcx
	testq	%rcx, %rcx
	jle	.Lp1_ivs
	movq	%r13, %rax
	movq	%r10, %r11
	andq	$-4, %r11
	leaq	(%r13,%r11,8), %r11	# r11 = &E[i][nj&~3] -- wait, I need start
	# Vector starts at col 0
	movq	%r13, %r11			# r11 = &E[i][0]
	movq	%r14, %r8			# r8 = &B[k][0]
.Lp1_iv:
	vmovupd	(%r8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r11), %ymm1, %ymm1
	vmovupd	%ymm1, (%r11)
	addq	$32, %r11
	addq	$32, %r8
	decq	%rcx
	jne	.Lp1_iv
.Lp1_ivs:
	# Scalar tail
	movq	%r10, %rax
	andl	$3, %eax
	testl	%eax, %eax
	je	.Lp1_id
	movq	%r10, %rcx
	andq	$-4, %rcx
	leaq	(%r13,%rcx,8), %r11	# r11 = &E[i][nj&~3]
	leaq	(%r14,%rcx,8), %r8	# r8 = &B[k][nj&~3]
	movl	%eax, %ecx
.Lp1_ivsl:
	movsd	(%r11), %xmm1
	movsd	(%r8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm1
	movsd	%xmm1, (%r11)
	addq	$8, %r11
	addq	$8, %r8
	decq	%rcx
	jne	.Lp1_ivsl
.Lp1_id:
	incq	%r11
	cmpq	%rbp, %r11
	jl	.Lp1_inner
	# Next row
	incq	%rbx
	addq	%r10, %r13			# r13 += nj
	movq	16(%rsp), %rax
	imulq	%rbx, %rax
	# r15 stays as A base
	cmpq	(%rsp), %rbx
	jl	.Lp1_outer

	# --- Product 2: F = C * D ---
	# nj x nl = (nj x nm) * (nm x nl)
	movq	8(%rsp), %r14			# r14 = nj
	movq	24(%rsp), %r10			# r10 = nl
	movq	32(%rsp), %rbp			# rbp = nm
	movq	64(%rsp), %r13			# r13 = F base
	movq	72(%rsp), %r15			# r15 = C base
	movq	80(%rsp), %r12			# r12 = D base

	movq	$0, %rbx
.Lp2_outer:
	# Zero F[i][0..nl-1]
	movq	%r10, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	testq	%rax, %rax
	jle	.Lp2_zs
	movq	%r13, %r11
.Lp2_zv:
	vmovdqu	$0x0, (%r11)
	addq	$32, %r11
	decq	%rax
	jne	.Lp2_zv
.Lp2_zs:
	movq	%r10, %rax
	andl	$3, %eax
	testl	%eax, %eax
	je	.Lp2_zd
	movq	%r13, %r11
	movq	%r10, %rcx
	andq	$-4, %rcx
	leaq	(%r11,%rcx,8), %r11
	movl	%eax, %ecx
.Lp2_zsl:
	movq	$0, (%r11)
	addq	$8, %r11
	decq	%rcx
	jne	.Lp2_zsl
.Lp2_zd:
	movq	$0, %r11
	movq	%rbp, %rax
.Lp2_inner:
	# C[i][k]
	movq	32(%rsp), %rcx
	imulq	%rbx, %rcx
	leaq	(%r15,%rcx,8), %r8
	movsd	(%r8,%r11,8), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	# D row k
	movq	24(%rsp), %rcx
	imulq	%r11, %rcx
	leaq	(%r12,%rcx,8), %r14
	movq	%r10, %rcx
	andq	$-4, %rcx
	shrq	$2, %rcx
	testq	%rcx, %rcx
	jle	.Lp2_ivs
	movq	%r13, %r11
	movq	%r14, %r8
.Lp2_iv:
	vmovupd	(%r8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r11), %ymm1, %ymm1
	vmovupd	%ymm1, (%r11)
	addq	$32, %r11
	addq	$32, %r8
	decq	%rcx
	jne	.Lp2_iv
.Lp2_ivs:
	movq	%r10, %rax
	andl	$3, %eax
	testl	%eax, %eax
	je	.Lp2_id
	movq	%r10, %rcx
	andq	$-4, %rcx
	leaq	(%r13,%rcx,8), %r11
	leaq	(%r14,%rcx,8), %r8
	movl	%eax, %ecx
.Lp2_ivsl:
	movsd	(%r11), %xmm1
	movsd	(%r8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm1
	movsd	%xmm1, (%r11)
	addq	$8, %r11
	addq	$8, %r8
	decq	%rcx
	jne	.Lp2_ivsl
.Lp2_id:
	incq	%r11
	cmpq	%rbp, %r11
	jl	.Lp2_inner
	incq	%rbx
	addq	%r10, %r13
	cmpq	8(%rsp), %rbx
	jl	.Lp2_outer

	# --- Product 3: G = E * F ---
	# ni x nl = (ni x nj) * (nj x nl)
	movq	(%rsp), %r14			# r14 = ni
	movq	24(%rsp), %r10			# r10 = nl
	movq	8(%rsp), %rbp			# rbp = nj
	movq	88(%rsp), %r13			# r13 = G base
	movq	40(%rsp), %r15			# r15 = E base
	movq	64(%rsp), %r12			# r12 = F base

	movq	$0, %rbx
.Lp3_outer:
	# Zero G[i][0..nl-1]
	movq	%r10, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	testq	%rax, %rax
	jle	.Lp3_zs
	movq	%r13, %r11
.Lp3_zv:
	vmovdqu	$0x0, (%r11)
	addq	$32, %r11
	decq	%rax
	jne	.Lp3_zv
.Lp3_zs:
	movq	%r10, %rax
	andl	$3, %eax
	testl	%eax, %eax
	je	.Lp3_zd
	movq	%r13, %r11
	movq	%r10, %rcx
	andq	$-4, %rcx
	leaq	(%r11,%rcx,8), %r11
	movl	%eax, %ecx
.Lp3_zsl:
	movq	$0, (%r11)
	addq	$8, %r11
	decq	%rcx
	jne	.Lp3_zsl
.Lp3_zd:
	movq	$0, %r11
	movq	%rbp, %rax
.Lp3_inner:
	# E[i][k]
	movq	8(%rsp), %rcx
	imulq	%rbx, %rcx
	leaq	(%r15,%rcx,8), %r8
	movsd	(%r8,%r11,8), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	# F row k
	movq	24(%rsp), %rcx
	imulq	%r11, %rcx
	leaq	(%r12,%rcx,8), %r14
	movq	%r10, %rcx
	andq	$-4, %rcx
	shrq	$2, %rcx
	testq	%rcx, %rcx
	jle	.Lp3_ivs
	movq	%r13, %r11
	movq	%r14, %r8
.Lp3_iv:
	vmovupd	(%r8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r11), %ymm1, %ymm1
	vmovupd	%ymm1, (%r11)
	addq	$32, %r11
	addq	$32, %r8
	decq	%rcx
	jne	.Lp3_iv
.Lp3_ivs:
	movq	%r10, %rax
	andl	$3, %eax
	testl	%eax, %eax
	je	.Lp3_id
	movq	%r10, %rcx
	andq	$-4, %rcx
	leaq	(%r13,%rcx,8), %r11
	leaq	(%r14,%rcx,8), %r8
	movl	%eax, %ecx
.Lp3_ivsl:
	movsd	(%r11), %xmm1
	movsd	(%r8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm1
	movsd	%xmm1, (%r11)
	addq	$8, %r11
	addq	$8, %r8
	decq	%rcx
	jne	.Lp3_ivsl
.Lp3_id:
	incq	%r11
	cmpq	%rbp, %r11
	jl	.Lp3_inner
	incq	%rbx
	addq	%r10, %r13
	cmpq	(%rsp), %rbx
	jl	.Lp3_outer

	vzeroupper
	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size mm3, .-mm3
	.section .note.GNU-stack, "", %progbits
