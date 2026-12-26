# heat3d: 3-D heat equation stencil, tsteps Jacobi-style sweeps (A->B then B->A per step).
# void heat3d(long tsteps, long n, double *A, double *B)
# GNU as, AT&T syntax, x86-64 System V, AVX/AVX2 + SSE scalar only (no AVX-512).
#
# Register map:
#   rbx = n, rbp = 8n, r12 = 8n^2, rsi = -8n, rdi = -8n^2 (negative strides)
#   r13/r14 = source/dest interior pointers, rdx/rcx = A/B bases (swapped each half step)
#   r15 = half-step counter (2*tsteps), r8 = n-4, r11 = n-2, r9/r10 = plane/row counters, rax = k
#   ymm8 = 0.125 broadcast, ymm9 = 0.25 broadcast
#
# Update: dst = 0.125*(six neighbors) + 0.25*center  ==  center + 0.125*(D_i+D_j+D_k).
# Note (fix over plan): after the k loop the pointers sit at (i,j,n-1), so the
# per-row correction is +16 bytes (2 elements) and the per-plane correction is
# +16n bytes (2n elements); this keeps r13/r14 exactly on the next row/plane start.

    .text
    .globl heat3d
    .type heat3d, @function
    .p2align 4
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # r15 = 2 * tsteps (each time step = two half steps)
    movq %rdi, %r15
    addq %r15, %r15

    # rbx = n
    movq %rsi, %rbx
    # rbp = 8n
    movq %rbx, %rbp
    shlq $3, %rbp
    # r12 = 8*n^2
    movq %rbx, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    movq %rax, %r12
    # rsi = -8n, rdi = -8n^2 (negative-stride index registers)
    movq %rbp, %rsi
    negq %rsi
    movq %r12, %rdi
    negq %rdi

    # load 4-wide broadcast constants
    vmovupd .Lc125(%rip), %ymm8
    vmovupd .Lc25(%rip), %ymm9

.Lhalf:
    # per-half-step limits
    movq %rbx, %r8
    subq $4, %r8            # r8 = n-4 : exclusive end for 4-wide vectors (k < n-4 => k+3 <= n-2)
    movq %rbx, %r11
    subq $2, %r11           # r11 = n-2 : inclusive end of interior / counts

    # seed pointers at element (1,1,1): base + 8*(n^2 + n + 1)
    movq %rdx, %r13
    addq %r12, %r13
    addq %rbp, %r13
    addq $8, %r13
    movq %rcx, %r14
    addq %r12, %r14
    addq %rbp, %r14
    addq $8, %r14

    # plane loop: i = 1 .. n-2
    movq %r11, %r9
.Lplane:
    # row loop: j = 1 .. n-2
    movq %r11, %r10
.Lrow:
    # k loop: k = 1 .. n-2
    movl $1, %eax

.Lvek:
    cmpq %r8, %rax
    jge .Ltail              # k >= n-4: full 4-wide vector no longer inside 1..n-2

    vmovupd -8(%r13), %ymm1         # src k-1 .. k+2
    vmovupd 8(%r13), %ymm2          # src k+1 .. k+4
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd (%r13,%rbp), %ymm2      # src(i,j+1,k..k+3)
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd (%r13,%rsi), %ymm2      # src(i,j-1,k..k+3)
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd (%r13,%r12), %ymm2      # src(i+1,j,k..k+3)
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd (%r13,%rdi), %ymm2      # src(i-1,j,k..k+3)
    vaddpd %ymm2, %ymm1, %ymm1      # ymm1 = sum of 6 neighbors
    vmovupd (%r13), %ymm0           # center
    vmulpd %ymm8, %ymm1, %ymm1      # * 0.125
    vmulpd %ymm9, %ymm0, %ymm0      # * 0.25
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14)
    addq $32, %r13
    addq $32, %r14
    addq $4, %rax
    jmp .Lvek

.Ltail:                             # scalar tail: k = k .. n-2 (0..3 elements)
    cmpq %r11, %rax
    jg .Lrowdone
    vmovsd -8(%r13), %xmm1
    vmovsd 8(%r13), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd (%r13,%rbp), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd (%r13,%rsi), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd (%r13,%r12), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd (%r13,%rdi), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd (%r13), %xmm0
    vmulsd %xmm8, %xmm1, %xmm1      # low lane of ymm8 is 0.125
    vmulsd %xmm9, %xmm0, %xmm0      # low lane of ymm9 is 0.25
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r14)
    addq $8, %r13
    addq $8, %r14
    addq $1, %rax
    jmp .Ltail

.Lrowdone:
    # pointers are now at (i, j, n-1); +2 elements lands on (i, j+1, 1)
    addq $16, %r13
    addq $16, %r14
    decq %r10
    jnz .Lrow

    # after last row, pointers at (i, n-1, 1); +2n elements lands on (i+1, 1, 1)
    addq %rbp, %r13
    addq %rbp, %r13
    addq %rbp, %r14
    addq %rbp, %r14
    decq %r9
    jnz .Lplane

    # swap source/destination bases for the second half step
    xchgq %rdx, %rcx
    decq %r15
    jnz .Lhalf

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 32
.Lc125:
    .double 0.125, 0.125, 0.125, 0.125
.Lc25:
    .double 0.25, 0.25, 0.25, 0.25
