    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 8
.Lconst_0125:
    .double 0.125

    .text
heat3d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # stack alignment (optional)

    # Save arguments in callee-saved regs
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Precompute common values
    movq    %r13, %r8           # n
    subq    $2, %r8             # n-2 (loop upper bound for interior)
    movq    %r13, %r9
    imulq   %r13, %r9           # n*n
    movq    %r9, %r10
    shlq    $3, %r10            # n*n*8 (i-stride in bytes)
    movq    %r13, %rax
    shlq    $3, %rax            # n*8 (j-stride in bytes)
    # we'll keep n*8 in rbx
    movq    %rax, %rbx

    # Outer loop over tsteps
    xorl    %ebp, %ebp          # step counter = 0
.Ltstep:
    cmpq    %r12, %rbp
    jae     .Ldone

    # ----- A -> B pass -----
    # i from 1 to n-2
    movq    $1, %rsi
.Li_loop_AB:
    cmpq    %r8, %rsi
    ja      .Ldone_i_AB

    # j from 1 to n-2
    movq    $1, %rdi
.Lj_loop_AB:
    cmpq    %r8, %rdi
    ja      .Ldone_j_AB

    # k from 1 to n-2
    movq    $1, %rcx
.Lk_loop_AB:
    cmpq    %r8, %rcx
    ja      .Ldone_k_AB

    # Compute index = ((i*n + j)*n + k) * 8
    movq    %rsi, %rax
    imulq   %r9, %rax           # i*n*n
    movq    %rdi, %r11
    imulq   %r13, %r11          # j*n
    addq    %r11, %rax
    addq    %rcx, %rax
    shlq    $3, %rax            # *8

    # Addresses: A[i,j,k] = r14 + rax, B[i,j,k] = r15 + rax
    # Neighbors:
    # i-1: offset - r10, i+1: offset + r10
    # j-1: offset - rbx, j+1: offset + rbx  (rbx = n*8)
    # k-1: offset - 8,   k+1: offset + 8

    leaq    (%r14,%rax), %r9    # A center (we'll reload)
    # Actually use r9 as scratch, recompute each time
    movq    %rax, %r11          # keep index

    # Load neighbors: use xmm0 = sum of 6 neighbors, xmm1 = center
    # i-1
    movq    %r11, %rdx
    subq    %r10, %rdx
    movsd   (%r14,%rdx), %xmm0
    # i+1
    movq    %r11, %rdx
    addq    %r10, %rdx
    addsd   (%r14,%rdx), %xmm0
    # j-1
    movq    %r11, %rdx
    subq    %rbx, %rdx
    addsd   (%r14,%rdx), %xmm0
    # j+1
    movq    %r11, %rdx
    addq    %rbx, %rdx
    addsd   (%r14,%rdx), %xmm0
    # k-1
    movq    %r11, %rdx
    subq    $8, %rdx
    addsd   (%r14,%rdx), %xmm0
    # k+1
    movq    %r11, %rdx
    addq    $8, %rdx
    addsd   (%r14,%rdx), %xmm0

    # center A[i,j,k]
    movsd   (%r14,%r11), %xmm1

    # B = A + 0.125 * (sum_neighbors - 6*A)
    # Compute 6*A
    movsd   %xmm1, %xmm2
    mulsd   .Lconst_0125(%rip), %xmm2  # 0.125*A
    # Actually we need 6*A first, then 0.125*(sum - 6A) + A
    # Better: compute new = A + 0.125*sum - 0.75*A = 0.25*A + 0.125*sum
    # Let's do straightforward:
    # temp = sum - 6*A
    # result = A + 0.125*temp
    movsd   %xmm1, %xmm2
    mulsd   .Lconst_0125(%rip), %xmm2  # 0.125*A
    # Hmm, we need 6*A, not 0.125*A. Let's compute properly.

    # Instead: compute 6*A
    movsd   %xmm1, %xmm2
    addsd   %xmm1, %xmm2       # 2A
    addsd   %xmm1, %xmm2       # 3A
    addsd   %xmm1, %xmm2       # 4A
    addsd   %xmm1, %xmm2       # 5A
    addsd   %xmm1, %xmm2       # 6A
    subsd   %xmm2, %xmm0       # sum - 6A
    mulsd   .Lconst_0125(%rip), %xmm0  # 0.125*(sum - 6A)
    addsd   %xmm1, %xmm0       # + A
    movsd   %xmm0, (%r15,%r11) # store to B

    # increment k
    incq    %rcx
    jmp     .Lk_loop_AB
.Ldone_k_AB:
    incq    %rdi
    jmp     .Lj_loop_AB
.Ldone_j_AB:
    incq    %rsi
    jmp     .Li_loop_AB
.Ldone_i_AB:

    # ----- B -> A pass -----
    # Same loops but source = B (r15) and dest = A (r14)
    movq    $1, %rsi
.Li_loop_BA:
    cmpq    %r8, %rsi
    ja      .Ldone_i_BA

    movq    $1, %rdi
.Lj_loop_BA:
    cmpq    %r8, %rdi
    ja      .Ldone_j_BA

    movq    $1, %rcx
.Lk_loop_BA:
    cmpq    %r8, %rcx
    ja      .Ldone_k_BA

    # Compute index
    movq    %rsi, %rax
    imulq   %r9, %rax           # i*n*n
    movq    %rdi, %r11
    imulq   %r13, %r11          # j*n
    addq    %r11, %rax
    addq    %rcx, %rax
    shlq    $3, %rax

    movq    %rax, %r11

    # Sum of neighbors from B (source)
    movq    %r11, %rdx
    subq    %r10, %rdx
    movsd   (%r15,%rdx), %xmm0
    movq    %r11, %rdx
    addq    %r10, %rdx
    addsd   (%r15,%rdx), %xmm0
    movq    %r11, %rdx
    subq    %rbx, %rdx
    addsd   (%r15,%rdx), %xmm0
    movq    %r11, %rdx
    addq    %rbx, %rdx
    addsd   (%r15,%rdx), %xmm0
    movq    %r11, %rdx
    subq    $8, %rdx
    addsd   (%r15,%rdx), %xmm0
    movq    %r11, %rdx
    addq    $8, %rdx
    addsd   (%r15,%rdx), %xmm0

    # center
    movsd   (%r15,%r11), %xmm1

    # compute new = A (dest) = center + 0.125*(sum - 6*center)
    movsd   %xmm1, %xmm2
    addsd   %xmm1, %xmm2
    addsd   %xmm1, %xmm2
    addsd   %xmm1, %xmm2
    addsd   %xmm1, %xmm2
    addsd   %xmm1, %xmm2       # 6*center
    subsd   %xmm2, %xmm0
    mulsd   .Lconst_0125(%rip), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r14,%r11) # store to A

    incq    %rcx
    jmp     .Lk_loop_BA
.Ldone_k_BA:
    incq    %rdi
    jmp     .Lj_loop_BA
.Ldone_j_BA:
    incq    %rsi
    jmp     .Li_loop_BA
.Ldone_i_BA:

    # increment tstep counter
    incq    %rbp
    jmp     .Ltstep

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size heat3d, .-heat3d
