    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B

    # Compute constants:
    movq    %rsi, %rax
    imulq   %rsi, %rax          # n*n
    movq    %rax, %r15          # r15 = n*n
    imulq   %rsi, %rax          # n*n*n
    movq    %rax, %rbp          # rbp = n^3 (not needed directly)

    # We'll use: r12 = n, r13 = A, r14 = B
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14

    # Precompute some index multipliers
    # For i,j,k loops: base = (i*n + j)*n + k
    # We'll iterate i from 1 to n-2, j from 1 to n-2, k from 1 to n-2

    # Outer loop over tsteps
    xorl    %ebx, %ebx          # t = 0
.Lt_loop:
    cmpq    %rdi, %rbx
    jge     .Ldone

    # Step 1: B = A + 0.125*(D_i A + D_j A + D_k A)
    # We'll compute for all interior points (i,j,k)
    # We'll do a triple loop with indices in registers.

    # Use r8  = i, r9  = j, r10 = k
    movq    $1, %r8
.Li_loop_B:
    cmpq    %r12, %r8
    jge     .Lafter_i_B
    subq    $1, %r12            # for compare: i <= n-2  =>  i < n-1
    cmpq    %r12, %r8
    je      .Lcontinue_i_B
    # Actually n-2 index means i <= n-2 => i < n-1
    # So check i < n-1
    movq    %r12, %r11
    addq    $1, %r11            # r11 = n
    cmpq    %r11, %r8
    jge     .Lcontinue_i_B
    # (We'll simplify by loops with explicit bounds)

    # Since loops get messy, let's set up clean index arithmetic.
    # We'll do i from 1 to n-2 inclusive => i < n-1
    # j from 1 to n-2 => j < n-1
    # k from 1 to n-2 => k < n-1

    # We'll use r12 = n-1 for comparisons
    movq    %r12, %r11
    decq    %r11                # r11 = n-1

    # i loop
    movq    $1, %r8
.Li_loop:
    cmpq    %r11, %r8
    jge     .Ldone_i

    # j loop
    movq    $1, %r9
.Lj_loop:
    cmpq    %r11, %r9
    jge     .Ldone_j

    # k loop
    movq    $1, %r10
.Lk_loop:
    cmpq    %r11, %r10
    jge     .Ldone_k

    # Compute index base = (i*n + j)*n + k
    movq    %r8, %rax
    imulq   %r12, %rax          # i*n
    addq    %r9, %rax           # i*n + j
    imulq   %r12, %rax          # (i*n+j)*n
    addq    %r10, %rax          # base index

    # Load A[i,j,k] and neighbors
    # A[i-1,j,k] = base - n^2
    movq    %rax, %rcx          # base
    subq    %r15, %rcx          # base - n*n
    movsd   (%r13,%rcx,8), %xmm0   # A[i-1,j,k]

    # A[i+1,j,k] = base + n^2
    movq    %rax, %rdx
    addq    %r15, %rdx
    movsd   (%r13,%rdx,8), %xmm1   # A[i+1,j,k]

    # A[i,j-1,k] = base - n
    movq    %rax, %rcx
    subq    %r12, %rcx
    movsd   (%r13,%rcx,8), %xmm2   # A[i,j-1,k]

    # A[i,j+1,k] = base + n
    movq    %rax, %rdx
    addq    %r12, %rdx
    movsd   (%r13,%rdx,8), %xmm3   # A[i,j+1,k]

    # A[i,j,k-1] = base - 1
    movq    %rax, %rcx
    decq    %rcx
    movsd   (%r13,%rcx,8), %xmm4   # A[i,j,k-1]

    # A[i,j,k+1] = base + 1
    movq    %rax, %rdx
    incq    %rdx
    movsd   (%r13,%rdx,8), %xmm5   # A[i,j,k+1]

    # A[i,j,k]
    movsd   (%r13,%rax,8), %xmm6

    # Compute D_i = A[i+1] - 2*A[i] + A[i-1]
    subpd   %xmm6, %xmm1
    subpd   %xmm6, %xmm0
    addpd   %xmm0, %xmm1        # xmm1 = D_i

    # D_j = A[j+1] - 2*A[j] + A[j-1]
    subpd   %xmm6, %xmm3
    subpd   %xmm6, %xmm2
    addpd   %xmm2, %xmm3        # xmm3 = D_j

    # D_k = A[k+1] - 2*A[k] + A[k-1]
    subpd   %xmm6, %xmm5
    subpd   %xmm6, %xmm4
    addpd   %xmm4, %xmm5        # xmm5 = D_k

    # Sum: D_i + D_j + D_k
    addpd   %xmm3, %xmm1
    addpd   %xmm5, %xmm1        # xmm1 = sum D

    # multiply by 0.125
    movsd   .Lconst_0_125(%rip), %xmm7
    mulsd   %xmm7, %xmm1

    # add A[i,j,k]
    addsd   %xmm6, %xmm1

    # store to B[i,j,k]
    movsd   %xmm1, (%r14,%rax,8)

    # next k
    incq    %r10
    jmp     .Lk_loop
.Ldone_k:
    # next j
    incq    %r9
    jmp     .Lj_loop
.Ldone_j:
    # next i
    incq    %r8
    jmp     .Li_loop
.Ldone_i:

    # Now step 2: A = B + 0.125*(D_i B + D_j B + D_k B)
    # We'll do the same loop, swapping A and B.

    # i loop
    movq    $1, %r8
.Li_loop_A:
    cmpq    %r11, %r8
    jge     .Ldone_i_A

    # j loop
    movq    $1, %r9
.Lj_loop_A:
    cmpq    %r11, %r9
    jge     .Ldone_j_A

    # k loop
    movq    $1, %r10
.Lk_loop_A:
    cmpq    %r11, %r10
    jge     .Ldone_k_A

    # compute base index
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %r10, %rax

    # Load B neighbors (since B is the input now)
    movq    %rax, %rcx
    subq    %r15, %rcx
    movsd   (%r14,%rcx,8), %xmm0   # B[i-1,j,k]

    movq    %rax, %rdx
    addq    %r15, %rdx
    movsd   (%r14,%rdx,8), %xmm1   # B[i+1,j,k]

    movq    %rax, %rcx
    subq    %r12, %rcx
    movsd   (%r14,%rcx,8), %xmm2   # B[i,j-1,k]

    movq    %rax, %rdx
    addq    %r12, %rdx
    movsd   (%r14,%rdx,8), %xmm3   # B[i,j+1,k]

    movq    %rax, %rcx
    decq    %rcx
    movsd   (%r14,%rcx,8), %xmm4   # B[i,j,k-1]

    movq    %rax, %rdx
    incq    %rdx
    movsd   (%r14,%rdx,8), %xmm5   # B[i,j,k+1]

    movsd   (%r14,%rax,8), %xmm6   # B[i,j,k]

    # D_i = B[i+1] - 2*B[i] + B[i-1]
    subpd   %xmm6, %xmm1
    subpd   %xmm6, %xmm0
    addpd   %xmm0, %xmm1

    # D_j
    subpd   %xmm6, %xmm3
    subpd   %xmm6, %xmm2
    addpd   %xmm2, %xmm3

    # D_k
    subpd   %xmm6, %xmm5
    subpd   %xmm6, %xmm4
    addpd   %xmm4, %xmm5

    addpd   %xmm3, %xmm1
    addpd   %xmm5, %xmm1

    movsd   .Lconst_0_125(%rip), %xmm7
    mulsd   %xmm7, %xmm1
    addsd   %xmm6, %xmm1

    movsd   %xmm1, (%r13,%rax,8)

    incq    %r10
    jmp     .Lk_loop_A
.Ldone_k_A:
    incq    %r9
    jmp     .Lj_loop_A
.Ldone_j_A:
    incq    %r8
    jmp     .Li_loop_A
.Ldone_i_A:

    # increment tstep counter
    incq    %rbx
    jmp     .Lt_loop

.Ldone:
    # restore registers
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .rodata
.Lconst_0_125:
    .double 0.125
.size heat3d, .-heat3d
