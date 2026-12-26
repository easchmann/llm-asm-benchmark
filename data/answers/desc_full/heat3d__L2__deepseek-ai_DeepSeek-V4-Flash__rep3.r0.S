# heat3d.S — x86-64 AVX2 implementation
# void heat3d(long tsteps, long n, double *A, double *B)
# Performs tsteps iterations of the explicit 3D heat stencil.

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               # align stack

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    # We will use:
    #   r12 = n
    #   r13 = A
    #   r14 = B
    #   r15 = tsteps
    movq    %rdi, %r15
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14

    # Compute constants used in loops:
    #   n-2 = number of interior planes in each dimension
    #   n^2 = elements per x-slice
    #   n^2*(n-2) etc for offsets
    movq    %r12, %rax
    subq    $2, %rax                # rax = n-2
    movq    %rax, %rbx              # rbx = n-2 (interior count)

    imulq   %r12, %rax              # rax = n*(n-2)
    movq    %rax, %r8               # r8 = n*(n-2) (used for y-stride between planes)

    imulq   %r12, %rax              # rax = n^2*(n-2)
    movq    %rax, %r9               # r9 = n^2*(n-2) (used for z-stride between slabs)

    # For each time step:
    #   1) B = A + 0.125 * (sum of second differences)
    #   2) A = B + 0.125 * (sum of second differences on B)
    #   Only interior points (i,j,k) with 1..n-2 are updated.

    # We'll loop over the three dimensions explicitly.
    # The innermost loop over k (fastest index) uses AVX2 to process 4 doubles at a time.

    # Loop over tsteps
    movq    %r15, %rax
    testq   %rax, %rax
    jle     .Ldone                  # if tsteps <= 0, exit

.Ltloop:
    # ---- Phase 1: B = A + 0.125 * Laplacian(A) ----
    # We'll iterate over interior points: i from 1 to n-2, j from 1 to n-2, k from 1 to n-2.
    # Use block to keep code readable.  We'll use r10 = i, r11 = j, rcx = k (temporarily).

    xorq    %r10, %r10              # i = 0 (then add 1)
    # loop over i
.Li_loop:
    incq    %r10                    # i = i+1
    cmpq    %rbx, %r10              # compare with n-2
    jg      .Li_done

    xorq    %r11, %r11              # j = 0
.Lj_loop:
    incq    %r11                    # j = j+1
    cmpq    %rbx, %r11
    jg      .Lj_done

    # Compute base offsets:
    # index = (i*n + j)*n + k
    # For phase 1 we use A for reading, writing to B.
    # We'll walk k from 1 to n-2, processing 4 elements per AVX2 iteration.

    movq    %r10, %rax
    imulq   %r12, %rax              # rax = i*n
    addq    %r11, %rax              # rax = i*n + j
    imulq   %r12, %rax              # rax = (i*n + j)*n
    movq    %rax, %rdx              # rdx = base offset for k=0

    # For each k in 1..n-2 step 4
    movq    $1, %rcx                # k = 1
.Lk_loop1:
    # If k > n-2, done
    cmpq    %rbx, %rcx
    jg      .Lk_done1

    # Load 4 doubles from A at (i,j,k) and neighbors.
    # We'll compute using prefetch? No, just load.

    # compute address of A[i,j,k]
    movq    %rdx, %rax
    addq    %rcx, %rax              # + k
    leaq    (%r13,%rax,8), %rsi     # rsi = &A[i,j,k]

    # same for B
    leaq    (%r14,%rax,8), %rdi     # rdi = &B[i,j,k]

    # Load central, plus neighbors in each direction
    # For k direction: A[k] , A[k-1], A[k+1]
    vmovupd (%rsi), %ymm0           # ymm0 = A[i,j,k..k+3]
    vmovupd -8(%rsi), %ymm1         # ymm1 = A[i,j,k-1..k+2]
    vmovupd 8(%rsi), %ymm2          # ymm2 = A[i,j,k+1..k+4]

    # For j direction: A[i,j-1,k], A[i,j+1,k]
    # compute offset for j±1: base + (j±1)*n
    movq    %r11, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r12, %rax              # (i*n + (j-1))*n
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %rsi2
    vmovupd (%rsi2), %ymm3          # ymm3 = A[i,j-1,k]

    movq    %r11, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %rsi3
    vmovupd (%rsi3), %ymm4          # ymm4 = A[i,j+1,k]

    # For i direction: A[i-1,j,k], A[i+1,j,k]
    movq    %r10, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %rsi4
    vmovupd (%rsi4), %ymm5          # ymm5 = A[i-1,j,k]

    movq    %r10, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %rsi5
    vmovupd (%rsi5), %ymm6          # ymm6 = A[i+1,j,k]

    # Compute D_i = ymm6 - 2*ymm0 + ymm5
    vaddpd  %ymm5, %ymm6, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5    # D_i

    # Compute D_j = ymm4 - 2*ymm0 + ymm3
    vaddpd  %ymm3, %ymm4, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3    # D_j

    # Compute D_k = ymm2 - 2*ymm0 + ymm1
    vaddpd  %ymm1, %ymm2, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1    # D_k

    # Sum D's
    vaddpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3    # ymm3 = D_i + D_j + D_k

    # B = A + 0.125 * sum
    vmulpd  .Lconst_0_125(%rip), %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0

    vmovupd %ymm0, (%rdi)          # store to B

    addq    $4, %rcx               # k += 4
    addq    $32, %rdx              # base (in doubles) += 4
    jmp     .Lk_loop1
.Lk_done1:

    incq    %r11
    jmp     .Lj_loop
.Lj_done:

    incq    %r10
    jmp     .Li_loop
.Li_done:

    # ---- Phase 2: A = B + 0.125 * Laplacian(B) ----
    # Same code but with A and B swapped.
    # We'll use same pattern, but reading from B, writing to A.

    xorq    %r10, %r10
.Li_loop2:
    incq    %r10
    cmpq    %rbx, %r10
    jg      .Li_done2

    xorq    %r11, %r11
.Lj_loop2:
    incq    %r11
    cmpq    %rbx, %r11
    jg      .Lj_done2

    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    movq    %rax, %rdx

    movq    $1, %rcx
.Lk_loop2:
    cmpq    %rbx, %rcx
    jg      .Lk_done2

    # addresses
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %rsi    # &B[i,j,k]
    leaq    (%r13,%rax,8), %rdi    # &A[i,j,k]

    vmovupd (%rsi), %ymm0
    vmovupd -8(%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2

    # j±1
    movq    %r11, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %rsi2
    vmovupd (%rsi2), %ymm3

    movq    %r11, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %rsi3
    vmovupd (%rsi3), %ymm4

    # i±1
    movq    %r10, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %rsi4
    vmovupd (%rsi4), %ymm5

    movq    %r10, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %rsi5
    vmovupd (%rsi5), %ymm6

    # D_i
    vaddpd  %ymm5, %ymm6, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5

    # D_j
    vaddpd  %ymm3, %ymm4, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3

    # D_k
    vaddpd  %ymm1, %ymm2, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1

    vaddpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3
    vmulpd  .Lconst_0_125(%rip), %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0

    vmovupd %ymm0, (%rdi)

    addq    $4, %rcx
    addq    $32, %rdx
    jmp     .Lk_loop2
.Lk_done2:

    incq    %r11
    jmp     .Lj_loop2
.Lj_done2:

    incq    %r10
    jmp     .Li_loop2
.Li_done2:

    decq    %r15
    jnz     .Ltloop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 32
.Lconst_0_125:
    .double 0.125, 0.125, 0.125, 0.125

    .size heat3d, .-heat3d
