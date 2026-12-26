#include <x86intrin.h>

.globl gemver
.type gemver, @function
.align 16
gemver:
    # rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = u1, r9 = v1
    # [rsp+8] = u2, [rsp+16] = v2, [rsp+24] = w, [rsp+32] = x, [rsp+40] = y, [rsp+48] = z

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15          # n
    movsd %xmm0, .LCalpha(%rip) # alpha
    movsd %xmm1, .LCbeta(%rip)  # beta
    movq %rcx, %r10          # A
    movq %r8, %r11           # u1
    movq %r9, %r12           # v1
    movq 8(%rsp), %r13       # u2
    movq 16(%rsp), %r14      # v2
    movq 24(%rsp), %rbp      # w
    movq 32(%rsp), %rbx      # x
    movq 40(%rsp), %r8       # y
    movq 48(%rsp), %r9       # z

    testq %r15, %r15
    jle .Lend

    # --- Step 1: A = A + u1*v1^T + u2*v2^T ---
    xorq %rax, %rax          # i = 0
.Louter1:
    # Load u1[i], u2[i]
    movsd (%r11,%rax,8), %xmm3  # u1[i]
    movsd (%r13,%rax,8), %xmm4  # u2[i]

    # Broadcast u1[i] and u2[i] to YMM registers
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4

    xorq %rcx, %rcx          # j = 0
.Linner1_vec:
    cmpq %r15, %rcx
    jae .Linner1_scalar_start

    # Load v1[j:j+3], v2[j:j+3]
    vmovupd (%r12,%rcx,8), %ymm0
    vmovupd (%r14,%rcx,8), %ymm1

    # Load A[i,j:j+3]
    vmovupd (%r10,%rax,8,%rcx,8), %ymm2

    # Compute u1[i]*v1[j:j+3] + u2[i]*v2[j:j+3]
    vmulpd %ymm3, %ymm0, %ymm0
    vmulpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    # A += update
    vaddpd %ymm2, %ymm0, %ymm2

    # Store A
    vmovupd %ymm2, (%r10,%rax,8,%rcx,8)

    addq $4, %rcx
    jmp .Linner1_vec

.Linner1_scalar_start:
    cmpq %r15, %rcx
    jae .Lnext_i1
.Linner1_scalar:
    movsd (%r12,%rcx,8), %xmm0   # v1[j]
    movsd (%r14,%rcx,8), %xmm1   # v2[j]
    mulsd %xmm3, %xmm0           # u1[i]*v1[j]
    mulsd %xmm4, %xmm1           # u2[i]*v2[j]
    addsd %xmm1, %xmm0
    addsd (%r10,%rax,8,%rcx,8), %xmm0
    movsd %xmm0, (%r10,%rax,8,%rcx,8)
    incq %rcx
    cmpq %r15, %rcx
    jb .Linner1_scalar

.Lnext_i1:
    incq %rax
    cmpq %r15, %rax
    jb .Louter1

    # --- Step 2: x = x + beta * A^T * y + z ---
    # Compute t = beta * A^T * y first into a temporary buffer? 
    # But we must update x in place. 
    # We can compute each x[i] separately using a dot product.
    # We need the updated A.
    # Since n is runtime, we use stack for temporary vector t of size n.
    # Allocate stack space for t (n * 8 bytes). Align to 32 bytes.
    movq %r15, %rax
    leaq 31(%rax), %rax
    andq $-32, %rax
    salq $3, %rax        # rax = n*8 rounded up to 32 bytes
    subq %rax, %rsp
    movq %rsp, %rdi      # rdi = t (temporary array)

    # Compute t = beta * A^T * y
    # t[j] = beta * sum_i A[i,j] * y[i]
    xorq %rax, %rax      # j = 0
.Louter2:
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    xorq %rcx, %rcx      # i = 0
.Linner2_vec:
    cmpq %r15, %rcx
    jae .Linner2_scalar_start

    # Load A[i,j], A[i+1,j], A[i+2,j], A[i+3,j] (strided load)
    # Since A is row-major, column elements are not contiguous.
    # We must load scalar or use vgatherdpd (AVX2). 
    # vgatherdpd is available in AVX2. Use it for 4 elements.
    # But we need indices: base = A + j*8, indices = [0, n*8, 2*n*8, 3*n*8]
    # However, vgatherdpd loads from memory using indices. 
    # We can precompute indices in a YMM register.
    # But n changes per outer loop? No, n is constant.
    # We can set up index vector once per j? Actually indices depend on i stride.
    # For fixed j, A[i,j] for i=0..3 are at A + j*8 + i*n*8.
    # So indices = [0, n*8, 2*n*8, 3*n*8] scaled by 8? 
    # vgatherdpd uses 64-bit indices scaled by 8? Actually vgatherdpd uses 64-bit indices, scale=8.
    # So we need indices = [0, n, 2n, 3n] in 64-bit elements.
    # We can prepare this in a YMM register once per outer loop.
    # But we are in inner loop over i. Let's restructure: vectorize over i (rows) for fixed j.
    # We'll use vgatherdpd to load 4 rows at a time.
    # Prepare index vector for i=rcx..rcx+3:
    # We'll do it inside the loop for simplicity (but it's expensive).
    # Better: use scalar for column access because strided access is slow.
    # Given complexity, we'll use scalar for Step 2 and 3 for correctness and simplicity.
    # But the problem says we may use AVX2. We'll use scalar loops for Steps 2 and 3.
    # However, we already used vector for Step 1. Let's keep Steps 2 and 3 scalar but unrolled.
    jmp .Linner2_scalar_start

.Linner2_scalar_start:
    cmpq %r15, %rcx
    jae .Lstore_t
.Linner2_scalar:
    movsd (%r10,%rcx,8,%rax,8), %xmm1   # A[i,j]
    mulsd (%r8,%rcx,8), %xmm1           # * y[i]
    addsd %xmm1, %xmm0
    incq %rcx
    cmpq %r15, %rcx
    jb .Linner2_scalar

.Lstore_t:
    mulsd .LCbeta(%rip), %xmm0
    movsd %xmm0, (%rdi,%rax,8)          # t[j] = beta * sum

    incq %rax
    cmpq %r15, %rax
    jb .Louter2

    # Now x = x + t + z
    xorq %rax, %rax
.Ladd_x:
    movsd (%rbx,%rax,8), %xmm0          # x
    addsd (%rdi,%rax,8), %xmm0          # + t
    addsd (%r9,%rax,8), %xmm0           # + z
    movsd %xmm0, (%rbx,%rax,8)          # store x
    incq %rax
    cmpq %r15, %rax
    jb .Ladd_x

    # Free temporary stack space
    movq %r15, %rax
    leaq 31(%rax), %rax
    andq $-32, %rax
    salq $3, %rax
    addq %rax, %rsp

    # --- Step 3: w = w + alpha * A * x ---
    # A is row-major, x is vector. Compute w[i] += alpha * sum_j A[i,j] * x[j]
    xorq %rax, %rax      # i = 0
.Louter3:
    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0
    xorq %rcx, %rcx      # j = 0
.Linner3_vec:
    cmpq %r15, %rcx
    jae .Linner3_scalar_start

    # Load A[i,j:j+3] and x[j:j+3]
    vmovupd (%r10,%rax,8,%rcx,8), %ymm1
    vmovupd (%rbx,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    # Horizontal add of ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm3
    addsd %xmm3, %xmm1
    addsd %xmm1, %xmm0

    addq $4, %rcx
    jmp .Linner3_vec

.Linner3_scalar_start:
    cmpq %r15, %rcx
    jae .Lstore_w
.Linner3_scalar:
    movsd (%r10,%rax,8,%rcx,8), %xmm1
    mulsd (%rbx,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    cmpq %r15, %rcx
    jb .Linner3_scalar

.Lstore_w:
    mulsd .LCalpha(%rip), %xmm0
    addsd (%rbp,%rax,8), %xmm0
    movsd %xmm0, (%rbp,%rax,8)

    incq %rax
    cmpq %r15, %rax
    jb .Louter3

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %r11
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
.LCalpha:
    .zero 8
.LCbeta:
    .zero 8
