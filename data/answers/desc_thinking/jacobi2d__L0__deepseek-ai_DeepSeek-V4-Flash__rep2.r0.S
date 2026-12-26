    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # We will use:
    # r12 = tsteps (loop over time)
    # r13 = n
    # r14 = A pointer
    # r15 = B pointer
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # Compute n-1 and n-2
    movq    %r13, %rax
    decq    %rax                 # n-1
    movq    %rax, %r10           # r10 = n-1 for inner loop bounds
    decq    %r13                 # r13 = n-2 (adjust for later use)
    movq    %r13, %r11           # r11 = n-2 for loop count

    # We'll loop over t from 0 to tsteps-1
    xorl    %ebx, %ebx           # t = 0

.Ltime_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Step 1: compute B from A
    # for i = 1 .. n-2
    #   for j = 1 .. n-2
    #     B[i*n + j] = 0.2*(A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[(i+1)*n+j] + A[(i-1)*n+j])
    # Use AVX2 to process 4 doubles at a time (32 bytes)

    movq    %r14, %rax           # A base
    movq    %r15, %rcx           # B base

    # i loop
    movq    $1, %r8              # i = 1
.Li_loop_B:
    cmpq    %r11, %r8            # i <= n-2 ?
    jg      .Lend_i_B

    # compute i*n for this i
    imulq   %r8, %r10, %r9       # r9 = i * (n-1) temporarily? We'll use n-1 as stride for now
    # Actually we need i*n, but we have n-1 in r10; we can compute differently.
    # We'll keep n in a spare reg: we still have original n in r12? No, r12 is tsteps.
    # We'll store n on stack.
    # So first, save original n somewhere:
    # We can recompute n = n-1+1? Better: keep original n in r13? r13 is n-2. Let's keep original n in rbp-8
    # For clarity, we will store original n at %rbp-8.
    # (We haven't decrement r13 permanently; but we changed it. We'll fix by saving original n on stack in prologue)
    # Actually we already decremented r13. Let's fix: we'll store original n in another register like rdx.
    # Since rdx is A pointer, we used r14 and r15. We can use rdx temporarily? rdx might be clobbered by integer ops but we can do.
    # Simplest: restore r13 to original n after computing n-2.
    # We'll just recompute n = r11 + 2
    leaq    2(%r11), %r13        # r13 = original n

    # Now compute base = A + i*n
    movq    %r13, %rax
    imulq   %r8, %rax
    leaq    (%r14,%rax,8), %rsi  # rsi = &A[i*n]

    # j loop, process 4 elements at a time
    movq    $1, %r9              # j = 1
.Lj_loop_B:
    cmpq    %r11, %r9            # j <= n-2 ?
    jg      .Lend_j_B

    # Load A[i*n+j], A[i*n+j-1], A[i*n+j+1], A[(i+1)*n+j], A[(i-1)*n+j]
    # We'll process 4 j's at once.
    movq    %r9, %r10
    decq    %r10                 # r10 = j-1
    # For vectorization, we must ensure we can do aligned loads of 4 doubles.
    # We'll just use unaligned loads (vmovupd) for simplicity.
    # Load 4 elements starting at offset j-1, j, j+1
    # We'll have 5 vectors: center, left, right, down, up.
    # Process for j, j+1, j+2, j+3.

    # We'll compute addresses.
    # For center: addr = A + (i*n + j)*8
    leaq    (%rsi,%r9,8), %rax          # &A[i*n+j]
    vmovupd (%rax), %ymm0               # ymm0 = A[i*n+j .. j+3]

    # left: offset j-1
    leaq    -8(%rax), %rcx              # &A[i*n+j-1]
    vmovupd (%rcx), %ymm1

    # right: offset j+1
    leaq    8(%rax), %rdx               # &A[i*n+j+1]
    vmovupd (%rdx), %ymm2

    # down: (i+1)*n + j
    leaq    (%rsi,%r13,8), %rsi_down    # actually more complex; we'll compute from base
    # We have rsi = &A[i*n]; so &A[(i+1)*n] = rsi + n*8
    movq    %rsi, %rbx
    addq    %r13, %rbx                  # not scaled by 8 yet
    imulq   $8, %rbx, %rbx              # scale
    # Or simpler: add n*8 to rsi
    movq    %r13, %rax
    shlq    $3, %rax                    # 8*n
    leaq    (%rsi,%rax), %rcx           # &A[(i+1)*n]
    leaq    (%rcx,%r9,8), %rdx          # + j
    vmovupd (%rdx), %ymm3

    # up: (i-1)*n + j
    subq    %rax, %rsi                  # &A[(i-1)*n] = rsi - 8*n
    leaq    (%rsi,%r9,8), %rdx
    vmovupd (%rdx), %ymm4

    # Now sum them
    vaddpd  %ymm1, %ymm0, %ymm0         # center + left
    vaddpd  %ymm2, %ymm0, %ymm0         # + right
    vaddpd  %ymm3, %ymm0, %ymm0         # + down
    vaddpd  %ymm4, %ymm0, %ymm0         # + up

    # Multiply by 0.2
    vmulpd  .Lc0p2(%rip), %ymm0, %ymm0

    # Store to B[i*n+j]
    # B base = r15, compute B + i*n
    movq    %r15, %rcx
    imulq   %r8, %r13, %rax             # i*n
    leaq    (%rcx,%rax,8), %rcx         # &B[i*n]
    leaq    (%rcx,%r9,8), %rdx
    vmovupd %ymm0, (%rdx)

    # Next j: j += 4
    addq    $4, %r9
    jmp     .Lj_loop_B

.Lend_j_B:
    # Next i
    incq    %r8
    jmp     .Li_loop_B

.Lend_i_B:

    # Step 2: compute A from B
    # Similar, but swap A and B
    movq    %r15, %rax           # B base (source)
    movq    %r14, %rcx           # A base (dest)

    movq    $1, %r8              # i = 1
.Li_loop_A:
    cmpq    %r11, %r8
    jg      .Lend_i_A

    leaq    2(%r11), %r13        # original n

    movq    %r13, %rax
    imulq   %r8, %rax
    leaq    (%r15,%rax,8), %rsi  # &B[i*n]  (source)

    movq    $1, %r9
.Lj_loop_A:
    cmpq    %r11, %r9
    jg      .Lend_j_A

    # Similar loads from B
    leaq    (%rsi,%r9,8), %rax          # &B[i*n+j]
    vmovupd (%rax), %ymm0
    leaq    -8(%rax), %rcx
    vmovupd (%rcx), %ymm1
    leaq    8(%rax), %rdx
    vmovupd (%rdx), %ymm2

    # down: (i+1)*n + j
    movq    %r13, %rax
    shlq    $3, %rax
    leaq    (%rsi,%rax), %rcx
    leaq    (%rcx,%r9,8), %rdx
    vmovupd (%rdx), %ymm3

    # up: (i-1)*n + j
    subq    %rax, %rsi
    leaq    (%rsi,%r9,8), %rdx
    vmovupd (%rdx), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  .Lc0p2(%rip), %ymm0, %ymm0

    # store to A[i*n+j]
    movq    %r14, %rcx
    imulq   %r8, %r13, %rax
    leaq    (%rcx,%rax,8), %rcx
    leaq    (%rcx,%r9,8), %rdx
    vmovupd %ymm0, (%rdx)

    addq    $4, %r9
    jmp     .Lj_loop_A

.Lend_j_A:
    incq    %r8
    jmp     .Li_loop_A

.Lend_i_A:

    incq    %rbx                    # t++
    jmp     .Ltime_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 32
.Lc0p2:
    .double 0.2, 0.2, 0.2, 0.2
    .size jacobi2d, .-jacobi2d
