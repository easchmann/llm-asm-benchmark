.globl jacobi1d
.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi1d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq  %rdi, %r14        # tsteps
    movq  %rsi, %rbx        # n
    movq  %rdx, %r12        # A
    movq  %rcx, %r13        # B

    # interior count = n - 2
    leaq  -2(%rbx), %rax    # rax = n - 2
    movq  %rax, %r15        # keep interior count in r15

    # vec_count = (n-2) / 4, rem = (n-2) % 4
    movq  %rax, %rdx
    shrq  $2, %rdx          # rdx = vec_count
    movq  %rdx, %rsi        # save vec_count
    andq  $3, %rax          # rax = rem

    # vector of 1/3
    movsd .LC0(%rip), %xmm7
    vbroadcastsd %xmm7, %ymm7   # ymm7 = [1/3]*4

    # Outer loop
    testq %r14, %r14
    jz    .Lend

.Louter:
    # ----- Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 -----
    movq  %r12, %rdx        # rdx = A
    movq  %r13, %rcx        # rcx = B
    movq  %rsi, %r8         # r8  = vec_count
    movq  %rax, %r9         # r9  = rem

    # Vector loop (if vec_count > 0)
    testq %r8, %r8
    jz    .Lscalar1

    leaq  8(%rdx), %r10     # r10 = A+8 → A[1]
    leaq  8(%rcx), %r11     # r11 = B+8 → B[1]

.Lvec1:
    vmovupd -8(%r10), %ymm0   # A[i-1 .. i+2]
    vmovupd   (%r10), %ymm1   # A[i   .. i+3]
    vmovupd  8(%r10), %ymm2   # A[i+1 .. i+4]
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)     # B[i .. i+3]

    addq $32, %r10
    addq $32, %r11
    decq  %r8
    jnz   .Lvec1

.Lscalar1:
    # Scalar remainder
    testq %r9, %r9
    jz    .Lphase2

    leaq  8(%rdx), %r10     # A+8 = A[1]
    leaq  8(%rcx), %r11     # B+8 = B[1]
    shlq  $3, %r9           # rem bytes? no — rem elements, but we can do loop using index
    # We'll use index-based: process last `rem` interior indices
    movq  %r15, %rcx        # interior count
    subq  %r9, %rcx          # start index for scalar (in 0-based count from 1?)
    # Actually simpler: use pointer from start + vec_count*32
    movq  %r12, %r10
    addq  $8, %r10
    movq  %r8,  %r11        # r8 is 0 after vec loop? we used it. Need a temp.
    # Rewrite: compute scalar start as base + interior_start_byte
    movq  %r12, %r10
    addq  $8, %r10
    movq  %rsi, %r11        # vec_count
    imulq $32, %r11, %r11
    addq  %r11, %r10        # r10 = A[1 + 4*vec_count]
    movq  %r13, %r11
    addq  $8, %r11
    addq  %r11, %r11        # r11 = B[1 + 4*vec_count]

    movq  %r9, %rax         # use rem counts (but we shifted earlier! fix)
    # Actually rem is still in rax original value (0–3). Let's reload.
    movq  %r15, %rax
    andq  $3, %rax          # rem again

.Lscalar_loop1:
    movsd -8(%r10), %xmm0
    addsd   (%r10), %xmm0
    addsd  8(%r10), %xmm0
    divsd  .LC0(%rip), %xmm0   # /3
    movsd  %xmm0, (%r11)
    addq   $8, %r10
    addq   $8, %r11
    decq   %rax
    jnz    .Lscalar_loop1

.Lphase2:
    # ----- Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 -----
    movq  %r13, %rdx        # source = B
    movq  %r12, %rcx        # dest   = A
    movq  %rsi, %r8         # vec_count
    movq  %r15, %rax
    andq  $3, %rax          # rem

    testq %r8, %r8
    jz    .Lscalar2

    leaq  8(%rdx), %r10     # B+8 → B[1]
    leaq  8(%rcx), %r11     # A+8 → A[1]

.Lvec2:
    vmovupd -8(%r10), %ymm0
    vmovupd   (%r10), %ymm1
    vmovupd  8(%r10), %ymm2
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq $32, %r10
    addq $32, %r11
    decq  %r8
    jnz   .Lvec2

.Lscalar2:
    testq %rax, %rax
    jz    .Louter_done

    movq  %r13, %r10
    addq  $8, %r10
    movq  %rsi, %r11
    imulq $32, %r11, %r11
    addq  %r11, %r10        # B[1 + 4*vec_count]
    movq  %r12, %r11
    addq  $8, %r11
    addq  %r11, %r11        # A[1 + 4*vec_count]  (note: bug? we'll just recompute)
    # recompute properly
    movq  %r12, %r11
    addq  $8, %r11
    addq  %rsi, %r11
    imulq $8, %r11, %r11    # A[1+4*vec_count] in bytes — careful: this is wrong. Let's do:
    # simpler: pointer arithmetic directly
    movq  %r12, %r11
    addq  $8, %r11
    movq  %rsi, %rcx
    imulq $32, %rcx, %rcx
    addq  %rcx, %r11        # A[1+4*vec_count]

    movq  %r15, %rax
    andq  $3, %rax          # rem

.Lscalar_loop2:
    movsd -8(%r10), %xmm0
    addsd   (%r10), %xmm0
    addsd  8(%r10), %xmm0
    divsd  .LC0(%rip), %xmm0
    movsd  %xmm0, (%r11)
    addq   $8, %r10
    addq   $8, %r11
    decq   %rax
    jnz    .Lscalar_loop2

.Louter_done:
    decq  %r14
    jnz   .Louter

.Lend:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

.section .rodata
.LC0:
    .double 3.0
