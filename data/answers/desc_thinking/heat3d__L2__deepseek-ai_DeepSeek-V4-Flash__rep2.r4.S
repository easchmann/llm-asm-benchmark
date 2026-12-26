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
    movq    %rsi, %r12          # r12 = n
    movq    %rdx, %r13          # r13 = A
    movq    %rcx, %r14          # r14 = B

    # Compute n*n in r15
    movq    %r12, %rax
    imulq   %r12, %rax
    movq    %rax, %r15          # r15 = n*n

    # Compute n-1 in r11 for loop bounds
    movq    %r12, %r11
    decq    %r11                # r11 = n-1

    # Outer loop over tsteps
    xorl    %ebx, %ebx          # t = 0
.Lt_loop:
    cmpq    %rdi, %rbx
    jge     .Ldone

    # Step 1: B = A + 0.125*(D_i A + D_j A + D_k A)
    # Loop over i, j, k from 1 to n-2 (i < n-1)
    movq    $1, %r8
.Li_loop_B:
    cmpq    %r11, %r8
    jge     .Ldone_i_B

    movq    $1, %r9
.Lj_loop_B:
    cmpq    %r11, %r9
    jge     .Ldone_j_B

    movq    $1, %r10
.Lk_loop_B:
    cmpq    %r11, %r10
    jge     .Ldone_k_B

    # Compute base index = (i*n + j)*n + k
    movq    %r8, %rax
    imulq   %r12, %rax          # i*n
    addq    %r9, %rax           # i*n + j
    imulq   %r12, %rax          # (i*n+j)*n
    addq    %r10, %rax          # base index

    # Load A neighbors (A is at r13)
    movq    %rax, %rcx
    subq    %r15, %rcx          # base - n*n
    movsd   (%r13,%rcx,8), %xmm0   # A[i-1,j,k]

    movq    %rax, %rdx
    addq    %r15, %rdx          # base + n*n
    movsd   (%r13,%rdx,8), %xmm1   # A[i+1,j,k]

    movq    %rax, %rcx
    subq    %r12, %rcx          # base - n
    movsd   (%r13,%rcx,8), %xmm2   # A[i,j-1,k]

    movq    %rax, %rdx
    addq    %r12, %rdx          # base + n
    movsd   (%r13,%rdx,8), %xmm3   # A[i,j+1,k]

    movq    %rax, %rcx
    decq    %rcx                # base - 1
    movsd   (%r13,%rcx,8), %xmm4   # A[i,j,k-1]

    movq    %rax, %rdx
    incq    %rdx                # base + 1
    movsd   (%r13,%rdx,8), %xmm5   # A[i,j,k+1]

    movsd   (%r13,%rax,8), %xmm6   # A[i,j,k]

    # Compute D_i = A[i+1] - 2*A[i] + A[i-1]
    subsd   %xmm6, %xmm1
    subsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm1        # xmm1 = D_i

    # D_j = A[j+1] - 2*A[j] + A[j-1]
    subsd   %xmm6, %xmm3
    subsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm3        # xmm3 = D_j

    # D_k = A[k+1] - 2*A[k] + A[k-1]
    subsd   %xmm6, %xmm5
    subsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm5        # xmm5 = D_k

    # Sum D_i + D_j + D_k
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    # multiply by 0.125
    movsd   .Lconst_0_125(%rip), %xmm7
    mulsd   %xmm7, %xmm1

    # add A[i,j,k]
    addsd   %xmm6, %xmm1

    # store to B[i,j,k]
    movsd   %xmm1, (%r14,%rax,8)

    incq    %r10
    jmp     .Lk_loop_B
.Ldone_k_B:
    incq    %r9
    jmp     .Lj_loop_B
.Ldone_j_B:
    incq    %r8
    jmp     .Li_loop_B
.Ldone_i_B:

    # Step 2: A = B + 0.125*(D_i B + D_j B + D_k B)
    movq    $1, %r8
.Li_loop_A:
    cmpq    %r11, %r8
    jge     .Ldone_i_A

    movq    $1, %r9
.Lj_loop_A:
    cmpq    %r11, %r9
    jge     .Ldone_j_A

    movq    $1, %r10
.Lk_loop_A:
    cmpq    %r11, %r10
    jge     .Ldone_k_A

    # Compute base index
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %r10, %rax

    # Load B neighbors (B is at r14)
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

    # D_i
    subsd   %xmm6, %xmm1
    subsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm1

    # D_j
    subsd   %xmm6, %xmm3
    subsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm3

    # D_k
    subsd   %xmm6, %xmm5
    subsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm5

    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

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

# Remove the problematic .size directive
