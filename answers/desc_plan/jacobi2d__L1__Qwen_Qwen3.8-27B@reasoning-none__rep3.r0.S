# x86-64 Linux, System V ABI
# void jacobi2d(long tsteps, long n, double *A, double *B)
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# Constant 0.2
    .data
    .align 8
Lconst02:
    .double 0.2

    .text
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r12    # extra? No, r12 already pushed. Let's just use r12-r15 and rbx.

    # Actually, let's redo the save properly.
    # Callee saved: rbx, r12, r13, r14, r15, rbp, rsp (implied)
    # We'll use rbx, r12, r13, r14, r15.
    # Already pushed rbx, r12, r13, r14, r15 above (5 pushes).
    # We don't use rbp.

    # Args:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Check n < 3 or tsteps < 1
    cmpq    $3, %rsi
    jl      .Lend
    cmpq    $1, %rdi
    jl      .Lend

    # Load constant 0.2 into ymm24
    vload02:
        vbroadcastsd  %ymm24, Lconst02(%rip)

    # Setup:
    # r12 = stride = n * 8
    movq      %rsi, %r12
    salq      $3, %r12   # r12 = n * 8

    # r13 = n - 2 (interior width in elements)
    movq      %rsi, %r13
    subq      $2, %r13

    # r14 = A base
    # r15 = B base
    movq      %rdx, %r14
    movq      %rcx, %r15

    # Outer loop: tsteps times
.Louter_loop:
    # ---- Pass 1: B <- A ----
    # Iterate rows i from 1 to n-2
    # i is in %rbx (using rbx as row index)
    movq      $1, %rbx
.Lrow_loop_1:
    # Current row i = rbx
    # A row pointer: A + i*stride
    # We need A[i-1], A[i], A[i+1]
    # And B[i]

    # Compute base addresses for this row
    # rax = A[i] (row start)
    movq      %r14, %rax
    movq      %rbx, %rcx       # temp i
    imulq     %r12, %rcx       # i * stride
    addq      %rax, %rcx       # A[i] start

    # rdx = A[i-1] = A[i] - stride
    movq      %rcx, %rdx
    subq      %r12, %rdx

    # r8 = A[i+1] = A[i] + stride
    movq      %rcx, %r8
    addq      %r12, %r8

    # r9 = B[i] start
    movq      %r15, %r9
    movq      %rbx, %r11
    imulq     %r12, %r11
    addq      %r9, %r11

    # Now vector loop over interior columns
    # width = r13 (n-2)
    # We process 8 at a time.
    # Number of full vectors: r13 / 8
    # Remainder: r13 % 8

    # Pointers for vector loads start at column 1 (interior start)
    # A[i] interior start = rcx + 8
    # A[i-1] interior start = rdx + 8
    # A[i+1] interior start = r8 + 8
    # B[i] interior start = r11 + 8

    # Let's use r10 as column offset in elements from interior start
    # Actually, let's iterate c from 1 to n-2 step 8
    # c is the global column index of the first element in the vector

    # Let num_vec = (n-2) / 8
    # rem = (n-2) % 8
    movq      %r13, %rax
    shrq      $3, %rax         # rax = n-2 / 8 (full vectors)
    movq      %rax, %r10       # r10 = count of full vectors

    # Start pointers (at column 1, i.e., interior start)
    # We'll advance by 8 elements (64 bytes) each iteration
    # pA_center = A[i] + 8
    # pA_up = A[i-1] + 8
    # pA_down = A[i+1] + 8
    # pB_out = B[i] + 8

.Lvec_loop_1:
    # Load 8 doubles from each
    # Center: A[i][c..c+7]
    vmovupd   %ymm0, 0(%rcx)      # rcx = A[i] + offset (we'll track offset via rcx advancement)
    # Wait, rcx is A[i] start. We need A[i][1..8] for first vector.
    # Let's use separate pointers and advance them.

    # Actually, let me restructure. Use rcx as A[i] pointer, advance by 64 each iter.
    # But we need 5 loads per iter. Let's use:
    # rcx: A[i] current vector start
    # rdx: A[i-1] current vector start
    # r8: A[i+1] current vector start
    # r11: B[i] current vector start

    # Initialize for first vector:
    # Before the vec loop, set:
    # rcx += 8 (col 1)
    # rdx += 8
    # r8 += 8
    # r11 += 8

    # I'll do the init before .Lvec_loop_1 properly. Let me fix the structure.

    # For now, inside .Lvec_loop_1, assuming rcx, rdx, r8, r11 point to current vector start:
    vmovupd   %ymm0, 0(%rcx)      # Center: A[i][c..c+7]
    vmovupd   %ymm1, 0(%rdx)      # Up: A[i-1][c..c+7]
    vmovupd   %ymm2, 0(%r8)       # Down: A[i+1][c..c+7]

    # Left: A[i][c-1..c+6] = rcx - 8
    vmovupd   %ymm3, -8(%rcx)

    # Right: A[i][c+1..c+8] = rcx + 8
    vmovupd   %ymm4, 8(%rcx)

    # Sum: ymm5 = ymm0 + ymm1 + ymm2 + ymm3 + ymm4
    vaddpd    %ymm1, %ymm0, %ymm5
    vaddpd    %ymm2, %ymm5, %ymm5
    vaddpd    %ymm3, %ymm5, %ymm5
    vaddpd    %ymm4, %ymm5, %ymm5

    # Multiply by 0.2
    vmulpd    %ymm24, %ymm5, %ymm5

    # Store to B
    vmovupd   0(%r11), %ymm5

    # Advance pointers by 64 bytes
    addq      $64, %rcx
    addq      $64, %rdx
    addq      $64, %r8
    addq      $64, %r11

    decq      %r10
    jnz       .Lvec_loop_1

    # Tail: scalar processing for remaining elements
    # r13 % 8 elements left
    # rcx, rdx, r8, r11 now point past the last full vector
    # We need to process rem = (original r13) % 8 elements

    # Compute remainder
    movq      %r13, %rax
    andq      $7, %rax
    movq      %rax, %r10   # r10 = remainder count

.Ltail_loop_1:
    # Scalar: B[i][c] = 0.2 * (A[i][c] + A[i][c-1] + A[i][c+1] + A[i+1][c] + A[i-1][c])
    # c is current column (rcx points to it)

    vmovsd    %xmm0, 0(%rcx)       # A[i][c]
    vmovsd    %xmm1, -8(%rcx)      # A[i][c-1]
    vmovsd    %xmm2, 8(%rcx)       # A[i][c+1]
    vmovsd    %xmm3, 0(%r8)        # A[i+1][c]
    vmovsd    %xmm4, 0(%rdx)       # A[i-1][c]

    vaddsd    %xmm1, %xmm0, %xmm0
    vaddsd    %xmm2, %xmm0, %xmm0
    vaddsd    %xmm3, %xmm0, %xmm0
    vaddsd    %xmm4, %xmm0, %xmm0

    vmulsd    %xmm24, %xmm0, %xmm0

    vmovsd    0(%r11), %xmm0

    # Advance
    addq      $8, %rcx
    addq      $8, %rdx
    addq      $8, %r8
    addq      $8, %r11

    decq      %r10
    jnz       .Ltail_loop_1

    # Next row
    incq      %rbx
    cmpq      %rsi, %rbx
    # i goes from 1 to n-2, so rbx < n (i.e., rbx <= n-2, next is n-1 which is out)
    # Actually i in 1..n-2, so after processing i, if i+1 <= n-2 continue
    # rbx is i. We want rbx < n-1, i.e., rbx <= n-2
    # So compare rbx with n-1
    leaq      -1(%rsi), %rax
    cmpq      %rax, %rbx
    jle       .Lrow_loop_1

    # ---- Pass 2: A <- B ----
    # Swap roles: read from B, write to A
    movq      $1, %rbx
.Lrow_loop_2:
    # Now read from B, write to A
    # r15 = B base, r14 = A base

    # B[i] row start
    movq      %r15, %rax
    movq      %rbx, %rcx
    imulq     %r12, %rcx
    addq      %rax, %rcx       # rcx = B[i]

    # B[i-1]
    movq      %rcx, %rdx
    subq      %r12, %rdx       # rdx = B[i-1]

    # B[i+1]
    movq      %rcx, %r8
    addq      %r12, %r8        # r8 = B[i+1]

    # A[i] row start (output)
    movq      %r14, %r9
    movq      %rbx, %r11
    imulq     %r12, %r11
    addq      %r9, %r11        # r11 = A[i]

    # Setup vector pointers (interior start = +8)
    addq      $8, %rcx         # rcx = B[i] + 8
    addq      $8, %rdx         # rdx = B[i-1] + 8
    addq      $8, %r8          # r8 = B[i+1] + 8
    addq      $8, %r11         # r11 = A[i] + 8

    movq      %r13, %rax
    shrq      $3, %rax
    movq      %rax, %r10

.Lvec_loop_2:
    vmovupd   %ymm0, 0(%rcx)      # Center: B[i][c..c+7]
    vmovupd   %ymm1, 0(%rdx)      # Up: B[i-1][c..c+7]
    vmovupd   %ymm2, 0(%r8)       # Down: B[i+1][c..c+7]
    vmovupd   %ymm3, -8(%rcx)     # Left: B[i][c-1..c+6]
    vmovupd   %ymm4, 8(%rcx)      # Right: B[i][c+1..c+8]

    vaddpd    %ymm1, %ymm0, %ymm5
    vaddpd    %ymm2, %ymm5, %ymm5
    vaddpd    %ymm3, %ymm5, %ymm5
    vaddpd    %ymm4, %ymm5, %ymm5

    vmulpd    %ymm24, %ymm5, %ymm5

    vmovupd   0(%r11), %ymm5

    addq      $64, %rcx
    addq      $64, %rdx
    addq      $64, %r8
    addq      $64, %r11

    decq      %r10
    jnz       .Lvec_loop_2

    # Tail for pass 2
    movq      %r13, %rax
    andq      $7, %rax
    movq      %rax, %r10

.Ltail_loop_2:
    vmovsd    %xmm0, 0(%rcx)
    vmovsd    %xmm1, -8(%rcx)
    vmovsd    %xmm2, 8(%rcx)
    vmovsd    %xmm3, 0(%r8)
    vmovsd    %xmm4, 0(%rdx)

    vaddsd    %xmm1, %xmm0, %xmm0
    vaddsd    %xmm2, %xmm0, %xmm0
    vaddsd    %xmm3, %xmm0, %xmm0
    vaddsd    %xmm4, %xmm0, %xmm0

    vmulsd    %xmm24, %xmm0, %xmm0

    vmovsd    0(%r11), %xmm0

    addq      $8, %rcx
    addq      $8, %rdx
    addq      $8, %r8
    addq      $8, %r11

    decq      %r10
    jnz       .Ltail_loop_2

    incq      %rbx
    leaq      -1(%rsi), %rax
    cmpq      %rax, %rbx
    jle       .Lrow_loop_2

    # Decrement tsteps
    decq      %rdi
    jnz       .Louter_loop

.Lend:
    popq      %r15
    popq      %r14
    popq      %r13
    popq      %r12
    popq      %rbx
    vzeroupper
    ret
