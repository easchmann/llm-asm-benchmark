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
    movq    %r12, %rax
    subq    $2, %rax                # rax = n-2
    movq    %rax, %rbx              # rbx = n-2 (interior count)

    # Loop over tsteps
    movq    %r15, %rax
    testq   %rax, %rax
    jle     .Ldone                  # if tsteps <= 0, exit

.Ltloop:
    # ---- Phase 1: B = A + 0.125 * Laplacian(A) ----
    # We'll iterate over interior points: i from 1 to n-2, j from 1 to n-2, k from 1 to n-2.
    
    movq    $1, %r10                # i = 1
.Li_loop:
    cmpq    %rbx, %r10
    jg      .Li_done

    movq    $1, %r11                # j = 1
.Lj_loop:
    cmpq    %rbx, %r11
    jg      .Lj_done

    # Compute base offset: (i*n + j)*n
    movq    %r10, %rax
    imulq   %r12, %rax              # rax = i*n
    addq    %r11, %rax              # rax = i*n + j
    imulq   %r12, %rax              # rax = (i*n + j)*n
    movq    %rax, %rdx              # rdx = base offset for k=0

    # For each k in 1..n-2 step 4 (but handle remainder)
    movq    $1, %rcx                # k = 1
.Lk_loop1:
    cmpq    %rbx, %rcx
    jg      .Lk_done1

    # Process up to 4 elements, but not beyond n-2
    movq    %rbx, %r8
    subq    %rcx, %r8               # r8 = (n-2) - k + 1
    cmpq    $4, %r8
    jge     .Lfull1
    # partial vector (use scalar path for remainder)
    # We'll just handle scalar for k remainder (1-3 elements)
    # For simplicity, we handle scalar always when near boundary
    jmp     .Lscalar1

.Lfull1:
    # compute address of A[i,j,k]
    movq    %rdx, %rax
    addq    %rcx, %rax              # + k
    leaq    (%r13,%rax,8), %rsi     # rsi = &A[i,j,k]
    leaq    (%r14,%rax,8), %rdi     # rdi = &B[i,j,k]

    # Load central, plus neighbors in each direction
    vmovupd (%rsi), %ymm0           # ymm0 = A[i,j,k..k+3]
    vmovupd -8(%rsi), %ymm1         # ymm1 = A[i,j,k-1..k+2]
    vmovupd 8(%rsi), %ymm2          # ymm2 = A[i,j,k+1..k+4]

    # For j direction: A[i,j-1,k], A[i,j+1,k]
    # compute offset for j-1: (i*n + (j-1))*n
    movq    %r10, %rax
    imulq   %r12, %rax              # rax = i*n
    movq    %r11, %r9
    subq    $1, %r9                 # r9 = j-1
    addq    %r9, %rax               # rax = i*n + (j-1)
    imulq   %r12, %rax              # rax = (i*n + (j-1))*n
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %r8
    vmovupd (%r8), %ymm3           # ymm3 = A[i,j-1,k]

    # for j+1
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    addq    $1, %r9                 # r9 = j+1
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %r8
    vmovupd (%r8), %ymm4           # ymm4 = A[i,j+1,k]

    # For i direction: A[i-1,j,k], A[i+1,j,k]
    # i-1
    movq    %r10, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %r8
    vmovupd (%r8), %ymm5           # ymm5 = A[i-1,j,k]

    # i+1
    movq    %r10, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %r8
    vmovupd (%r8), %ymm6           # ymm6 = A[i+1,j,k]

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

    addq    $4, %rcx
    addq    $32, %rdx              # base offset += 4
    jmp     .Lk_loop1

.Lscalar1:
    # Scalar fallback for remaining k values (1-3)
    # Recompute base offset for this k
    movq    %rdx, %rax
    addq    %rcx, %rax             # + k
    leaq    (%r13,%rax,8), %rsi    # A[i,j,k]
    leaq    (%r14,%rax,8), %rdi    # B[i,j,k]

    # Load central and neighbors (scalar)
    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2

    # j-1
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    subq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm3

    # j+1
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    addq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm4

    # i-1
    movq    %r10, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm5

    # i+1
    movq    %r10, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm6

    # Compute laplacian scalar
    addsd   %xmm5, %xmm6
    subsd   %xmm0, %xmm6
    subsd   %xmm0, %xmm6           # D_i

    addsd   %xmm3, %xmm4
    subsd   %xmm0, %xmm4
    subsd   %xmm0, %xmm4           # D_j

    addsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2           # D_k

    addsd   %xmm6, %xmm4
    addsd   %xmm2, %xmm4           # sum

    mulsd   .Lconst_0_125_s(%rip), %xmm4
    addsd   %xmm0, %xmm4

    movsd   %xmm4, (%rdi)

    incq    %rcx
    jmp     .Lk_loop1

.Lk_done1:
    incq    %r11
    jmp     .Lj_loop
.Lj_done:

    incq    %r10
    jmp     .Li_loop
.Li_done:

    # ---- Phase 2: A = B + 0.125 * Laplacian(B) ----
    # Same structure but reading from B, writing to A.

    movq    $1, %r10                # i = 1
.Li_loop2:
    cmpq    %rbx, %r10
    jg      .Li_done2

    movq    $1, %r11                # j = 1
.Lj_loop2:
    cmpq    %rbx, %r11
    jg      .Lj_done2

    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    movq    %rax, %rdx              # base offset

    movq    $1, %rcx                # k = 1
.Lk_loop2:
    cmpq    %rbx, %rcx
    jg      .Lk_done2

    # Check if full vector
    movq    %rbx, %r8
    subq    %rcx, %r8
    cmpq    $4, %r8
    jge     .Lfull2
    jmp     .Lscalar2

.Lfull2:
    movq    %rdx, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %rsi    # &B[i,j,k]
    leaq    (%r13,%rax,8), %rdi    # &A[i,j,k]

    vmovupd (%rsi), %ymm0
    vmovupd -8(%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2

    # j-1
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    subq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %r8
    vmovupd (%r8), %ymm3

    # j+1
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    addq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %r8
    vmovupd (%r8), %ymm4

    # i-1
    movq    %r10, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %r8
    vmovupd (%r8), %ymm5

    # i+1
    movq    %r10, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %r8
    vmovupd (%r8), %ymm6

    # Compute D_i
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

.Lscalar2:
    movq    %rdx, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %rsi    # &B[i,j,k]
    leaq    (%r13,%rax,8), %rdi    # &A[i,j,k]

    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2

    # j-1
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    subq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r14,%rax,8), %xmm3

    # j+1
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    addq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r14,%rax,8), %xmm4

    # i-1
    movq    %r10, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r14,%rax,8), %xmm5

    # i+1
    movq    %r10, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r14,%rax,8), %xmm6

    addsd   %xmm5, %xmm6
    subsd   %xmm0, %xmm6
    subsd   %xmm0, %xmm6

    addsd   %xmm3, %xmm4
    subsd   %xmm0, %xmm4
    subsd   %xmm0, %xmm4

    addsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2

    addsd   %xmm6, %xmm4
    addsd   %xmm2, %xmm4

    mulsd   .Lconst_0_125_s(%rip), %xmm4
    addsd   %xmm0, %xmm4

    movsd   %xmm4, (%rdi)

    incq    %rcx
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
.Lconst_0_125_s:
    .double 0.125

    .size heat3d, .-heat3d
