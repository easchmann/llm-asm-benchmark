    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # align stack

    # Store parameters
    movq    %rdi, %r15         # tsteps
    movq    %rsi, %r14         # n
    movq    %rdx, %r13         # A
    movq    %rcx, %r12         # B

    # If n <= 2, return
    cmpq    $3, %r14
    jl      .Ldone

    # Compute n-2 (interior count)
    movq    %r14, %rbx
    subq    $2, %rbx           # rbx = n-2

    # We'll need offsets
    movq    %r14, %rax
    imulq   %r14, %rax         # n*n
    movq    %rax, %r8          # r8 = n*n
    imulq   %r14, %rax
    movq    %rax, %r9          # r9 = n^3 (unused)

    # For each time step
    movq    $0, %r10           # tstep counter
.Ltstep_loop:
    cmpq    %r15, %r10
    jge     .Ldone

    # --- Step A -> B ---
    # Iterate i from 1 to n-2
    movq    $1, %r11           # i
.Li_loop_ab:
    cmpq    %r14, %r11
    jge     .Ldone_ab          # if i >= n, done this phase

    # Compute row offset for A: ((i)*n + j)*n + k
    # We'll loop j from 1 to n-2
    movq    $1, %rbx           # j
.Lj_loop_ab:
    cmpq    %r14, %rbx
    jge     .Lnext_i_ab

    # Compute base index for A: ((i*n + j)*n + 1) (k starts at 1)
    movq    %r11, %rax
    imulq   %r14, %rax         # i*n
    addq    %rbx, %rax         # i*n + j
    imulq   %r14, %rax         # (i*n+j)*n
    addq    $1, %rax           # +k (k=1)
    leaq    (%r13,%rax,8), %rdx    # pointer to A[i][j][1]

    # For B, same offset but base B
    leaq    (%r12,%rax,8), %rcx    # pointer to B[i][j][1]

    # Loop k from 1 to n-2
    movq    $1, %rsi           # k
.Lk_loop_ab:
    cmpq    %r14, %rsi
    jge     .Lnext_k_ab

    # Load A[i][j][k] and neighbors
    # A[i][j][k]
    movsd   (%rdx), %xmm0
    # A[i][j][k+1]
    movsd   8(%rdx), %xmm1
    # A[i][j][k-1]
    movsd   -8(%rdx), %xmm2
    # A[i][j+1][k] (offset n*8)
    movsd   (%rdx,%r14,8), %xmm3
    # A[i][j-1][k] (offset -n*8)
    movsd   (%rdx,%r14,8), %xmm4
    subq    %r14, %rax         # temp
    # Actually easier: use separate pointers for neighbors
    # We'll reload - let's use separate index calculation

    # Instead, we'll compute using explicit offsets:
    # For A, we need:
    #   a_center = A[((i*n+j)*n+k)]
    #   a_i_plus = A[((i+1)*n+j)*n+k]   => + n*n*8
    #   a_i_minus = A[((i-1)*n+j)*n+k]  => - n*n*8
    #   a_j_plus = A[(i*n+j+1)*n+k]     => + n*8
    #   a_j_minus = A[(i*n+j-1)*n+k]    => - n*8
    #   a_k_plus = A[((i*n+j)*n+k+1)]   => +8
    #   a_k_minus = A[((i*n+j)*n+k-1)]  => -8

    # Compute base pointer for A
    movq    %r11, %rax
    imulq   %r14, %rax         # i*n
    addq    %rbx, %rax         # i*n + j
    imulq   %r14, %rax         # (i*n+j)*n
    addq    %rsi, %rax         # +k
    leaq    (%r13,%rax,8), %rdx   # A base

    # Load values
    movsd   (%rdx), %xmm0       # center
    movsd   8(%rdx), %xmm1      # k+1
    movsd   -8(%rdx), %xmm2     # k-1
    movsd   (%rdx,%r14,8), %xmm3 # j+1 (offset n*8)
    movsd   -8(%rdx,%r14,8), %xmm4 # j-1 (wrong, we need -n*8)
    # Better compute offsets separately
    movsd   -8(%rdx,%r14,8), %xmm4 # j-1 (this is actually k-1 for j-1? No)
    # Let's redo properly:

    # Recompute for j+1: offset n*8
    movsd   8(%rdx,%r14,8), %xmm5  # j+1,k+? no - this is wrong

    # Okay, let's use pointers:
    leaq    -8(%rdx), %rax     # A[i][j][k-1]
    leaq    8(%rdx), %rcx      # A[i][j][k+1]
    leaq    -8(%rdx,%r14,8), %r8  # A[i][j-1][k]  (offset -n*8)
    leaq    8(%rdx,%r14,8), %r9   # A[i][j+1][k]  (offset +n*8)
    # For i+1: offset n*n*8
    movq    %r14, %rax
    imulq   %r14, %rax         # n*n
    imulq   $8, %rax           # n*n*8
    leaq    (%rdx,%rax), %rsi  # A[i+1][j][k]
    subq    %rax, %rdi         # A[i-1][j][k] (use another reg)
    movq    %rdx, %rdi
    subq    %rax, %rdi

    # Load all values
    movsd   (%rdx), %xmm0      # center
    movsd   (%rcx), %xmm1      # k+1
    movsd   (%rax), %xmm2      # k-1
    movsd   (%r9), %xmm3       # j+1
    movsd   (%r8), %xmm4       # j-1
    movsd   (%rsi), %xmm5      # i+1
    movsd   (%rdi), %xmm6      # i-1

    # Compute B[i][j][k] = A_center + 0.125*(sum of neighbors - 6*A_center)
    # = A_center + 0.125*( (a_i+1 + a_i-1 + a_j+1 + a_j-1 + a_k+1 + a_k-1) - 6*A_center )
    # Compute sum: xmm1+xmm2+xmm3+xmm4+xmm5+xmm6 - 6*xmm0
    addsd   %xmm2, %xmm1       # xmm1 += xmm2
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1       # xmm1 = sum of 6 neighbors

    # 6*center
    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2       # 6*center

    subsd   %xmm2, %xmm1       # sum - 6*center

    # Multiply by 0.125
    mulsd   .Lc125(%rip), %xmm1

    # Add center
    addsd   %xmm0, %xmm1       # result

    # Store to B
    # Compute B address
    movq    %r11, %rax
    imulq   %r14, %rax
    addq    %rbx, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax         # k
    leaq    (%r12,%rax,8), %rcx
    movsd   %xmm1, (%rcx)

    # Next k
    incq    %rsi
    jmp     .Lk_loop_ab

.Lnext_k_ab:
    incq    %rbx
    jmp     .Lj_loop_ab

.Lnext_i_ab:
    incq    %r11
    jmp     .Li_loop_ab

.Ldone_ab:
    # --- Step B -> A ---
    # Same but swapping A and B
    movq    $1, %r11           # i
.Li_loop_ba:
    cmpq    %r14, %r11
    jge     .Ldone_ba

    movq    $1, %rbx           # j
.Lj_loop_ba:
    cmpq    %r14, %rbx
    jge     .Lnext_i_ba

    # Loop k
    movq    $1, %rsi           # k
.Lk_loop_ba:
    cmpq    %r14, %rsi
    jge     .Lnext_k_ba

    # Compute B base = B[i][j][k]
    movq    %r11, %rax
    imulq   %r14, %rax
    addq    %rbx, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    leaq    (%r12,%rax,8), %rdx   # B base

    # Load center and neighbors
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   -8(%rdx), %xmm2
    movsd   (%rdx,%r14,8), %xmm3
    movsd   -8(%rdx,%r14,8), %xmm4  # j-1 (offset -n*8)
    # For j-1, offset is -n*8
    movq    %r14, %rax
    imulq   $8, %rax
    subq    %rax, %r8
    movsd   (%r8), %xmm4      # j-1
    # For i+1/i-1: offset n*n*8
    movq    %r14, %rax
    imulq   %r14, %rax
    imulq   $8, %rax           # n*n*8
    leaq    (%rdx,%rax), %r9   # i+1
    movq    %rdx, %r8
    subq    %rax, %r8          # i-1
    movsd   (%r9), %xmm5
    movsd   (%r8), %xmm6

    # Sum neighbors
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    # 6*center
    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2

    subsd   %xmm2, %xmm1
    mulsd   .Lc125(%rip), %xmm1
    addsd   %xmm0, %xmm1

    # Store to A
    movq    %r11, %rax
    imulq   %r14, %rax
    addq    %rbx, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    leaq    (%r13,%rax,8), %rcx
    movsd   %xmm1, (%rcx)

    incq    %rsi
    jmp     .Lk_loop_ba

.Lnext_k_ba:
    incq    %rbx
    jmp     .Lj_loop_ba

.Lnext_i_ba:
    incq    %r11
    jmp     .Li_loop_ba

.Ldone_ba:
    incq    %r10
    jmp     .Ltstep_loop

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
.Lc125:
    .double 0.125
    .size heat3d, .-heat3d
