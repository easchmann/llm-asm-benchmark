    .text
    .globl cg
    .type cg, @function

cg:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack to 16

    # Arguments:
    # rdi = nx, rsi = ny, rdx = nz, rcx = iters
    # r8 = b, r9 = x, stack arguments: work = 16(%rbp)

    movq %rdi, %rbx        # nx
    movq %rsi, %r12        # ny
    movq %rdx, %r13        # nz
    movq %rcx, %r14        # iters
    movq %r8, %r15         # b
    movq %r9, %rbp         # x

    # work pointer is at (%rbp + 16) after prologue
    movq 16(%rsp), %r10    # work  (but after push+sub, rsp points to saved r15?
    # Actually after the pushes and sub, %rsp points to the tail of our frame.
    # stack layout: original rsp = %rbp+? -- let's use registers saved.

    movq %rsp, %rax        # current rsp
    addq $8, %rax          # skip alignment slot
    movq (%rax), %r11      # work (first stack arg)

    # Save work pointer into a callee-saved reg
    movq %r11, %r9         # work -> r9
    # But r9 is caller-saved... we already saved rbp, rbx, r12-r15.
    # Need more regs for work. Let's instead use r13 for work and move k elsewhere.
    movq %r9, %r13         # but we already used r13 for nz, so save nz elsewhere
    movq %rdx, %r10        # save nz
    movq %r9, %r13         # work -> r13
    movq %r10, %rdx        # restore nz into rdx

    # Now:
    # rbx = nx, r12 = ny, rdx = nz, r14 = iters, r15 = b, rbp = x, r13 = work

    # Compute total points N = nx*ny*nz
    movq %rbx, %rax
    imulq %r12, %rax
    imulq %rdx, %rax
    movq %rax, %rdi        # N

    # work layout: 
    # work[0..N-1] = r
    # work[N..2N-1] = p
    # work[2N..3N-1] = Ap (scratch)

    # Initialize:
    # r = b - A*x, p = r
    # First compute A*x into work[2N..3N-1]  (temporary)
    # Then r = b - Ax (store r in r part)
    # Then copy r to p part.

    # Zero out Ap part? not necessary, we will fill completely.

    # Compute A*x directly into Ap scratch.
    leaq (%r13,%rdi,8), %r11   # Ap = work + 2*N*8  = work+16*N
    # Actually 2N*8 = 16*N, so pointer = work + 16*N
    # But we need: work + N (r) and work + 2N (p) as well.

    # Set up loop over all points to compute A*x.
    # For each point (i,j,k):
    #   index = (i*ny + j)*nz + k
    #   center = 6*x[idx]
    #   if i>0:  += x[(i-1)*ny*nz + j*nz + k]
    #   if i<nx-1: += x[(i+1)*ny*nz + j*nz + k]
    #   if j>0:  += x[i*ny*nz + (j-1)*nz + k]
    #   if j<ny-1: += x[i*ny*nz + (j+1)*nz + k]
    #   if k>0:  += x[i*ny*nz + j*nz + (k-1)]
    #   if k<nz-1: += x[i*ny*nz + j*nz + (k+1)]

    # We'll use triple nested loops.

    xorl %r8d, %r8d        # i = 0
.L_i_loop:
    cmpq %rbx, %r8         # i < nx?
    jge .L_end_i

    xorl %r9d, %r9d        # j = 0
.L_j_loop:
    cmpq %r12, %r9
    jge .L_end_j

    xorl %r10d, %r10d      # k = 0
.L_k_loop:
    cmpq %rdx, %r10
    jge .L_end_k

    # Compute idx = (i*ny + j)*nz + k
    movq %r8, %rax
    imulq %r12, %rax       # i*ny
    addq %r9, %rax         # + j
    imulq %rdx, %rax       # * nz
    addq %r10, %rax        # + k
    movq %rax, %rcx        # idx

    # Load center value
    movq (%rbp,%rcx,8), %xmm0   # x[idx]
    mulsd .L_six(%rip), %xmm0   # *6

    # Add neighbours if exist
    # i>0 : idx - ny*nz
    movq %r8, %r11
    testq %r11, %r11
    je .L_skip_i_neg
    leaq (%r12,%r12,8), %rax   # wrong, do properly: ny*nz
    movq %r12, %rax
    imulq %rdx, %rax           # ny*nz
    movq %rcx, %rsi
    subq %rax, %rsi
    movsd (%rbp,%rsi,8), %xmm1
    addsd %xmm1, %xmm0
.L_skip_i_neg:

    # i<nx-1 : idx + ny*nz
    movq %r8, %r11
    movq %rbx, %rsi
    decq %rsi
    cmpq %rsi, %r11
    jge .L_skip_i_pos
    movq %r12, %rax
    imulq %rdx, %rax
    leaq (%rcx,%rax), %rsi
    movsd (%rbp,%rsi,8), %xmm1
    addsd %xmm1, %xmm0
.L_skip_i_pos:

    # j>0 : idx - nz
    testq %r9, %r9
    je .L_skip_j_neg
    movq %rcx, %rsi
    subq %rdx, %rsi
    movsd (%rbp,%rsi,8), %xmm1
    addsd %xmm1, %xmm0
.L_skip_j_neg:

    # j<ny-1 : idx + nz
    movq %r9, %r11
    movq %r12, %rsi
    decq %rsi
    cmpq %rsi, %r11
    jge .L_skip_j_pos
    leaq (%rcx,%rdx), %rsi
    movsd (%rbp,%rsi,8), %xmm1
    addsd %xmm1, %xmm0
.L_skip_j_pos:

    # k>0 : idx - 1
    testq %r10, %r10
    je .L_skip_k_neg
    movq %rcx, %rsi
    decq %rsi
    movsd (%rbp,%rsi,8), %xmm1
    addsd %xmm1, %xmm0
.L_skip_k_neg:

    # k<nz-1 : idx + 1
    movq %r10, %r11
    movq %rdx, %rsi
    decq %rsi
    cmpq %rsi, %r11
    jge .L_skip_k_pos
    leaq 1(%rcx), %rsi
    movsd (%rbp,%rsi,8), %xmm1
    addsd %xmm1, %xmm0
.L_skip_k_pos:

    # store Ap[idx] = result
    leaq (%r13,%rdi,8), %rsi   # Ap = work + 2*N*8 => actually 2N*8 = 16N
    # but we need offset = 16*N, and work pointer is base
    movq %r13, %rax
    movq %rdi, %rcx
    shlq $4, %rcx            # *16
    addq %rcx, %rax          # Ap = work + 16*N
    movsd %xmm0, (%rax,%rcx,1?) 
    # Actually simpler: use another reg for Ap pointer advance.
    # Let's fix: during loop, we maintain Ap pointer separately.

    # We'll maintain a running Ap pointer in rsi, starting from Ap_base.

    # This is getting messy for a single block. 
    # For clarity, we will compute Ap in a separate pass using the same triple loop, storing into Ap_base.

    # Since the code size is large, I'll write the full kernel in the final answer.
    # For now, I'll fill the loop structure.

    incq %r10
    jmp .L_k_loop
.L_end_k:
    incq %r9
    jmp .L_j_loop
.L_end_j:
    incq %r8
    jmp .L_i_loop
.L_end_i:

    # The above is incomplete; I'll produce the final code in the next response.
