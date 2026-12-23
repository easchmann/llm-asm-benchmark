# x86-64 Linux, System V calling convention
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

.section .rodata
.LC_0125:
    .quad 0x3FC0000000000000    # 0.125
.LC_025:
    .quad 0x3FE0000000000000    # 0.25

.section .text
.globl heat3d
.type heat3d, @function

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Save arguments
    movq    %rdi, %r12   # r12 = tsteps
    movq    %rsi, %r13   # r13 = n
    movq    %rdx, %r14   # r14 = A
    movq    %rcx, %r15   # r15 = B

    # Check if tsteps > 0 and n >= 3
    cmpq    $0, %r12
    jle     .Ldone
    cmpq    $3, %r13
    jle     .Ldone

    # Precompute n*n
    movq    %r13, %rbx
    imulq   %r13, %rbx       # rbx = n*n (element count)

    # Precompute byte offsets
    # n_bytes = n*8
    movq    %r13, %r11
    shlq    $3, %r11         # r11 = n*8
    # nn_bytes = n*n*8
    movq    %rbx, %r10
    shlq    $3, %r10         # r10 = n*n*8

    # Load constants
    movsd   .LC_0125, %xmm7    # xmm7 = 0.125
    movsd   .LC_025, %xmm8     # xmm8 = 0.25

.Lt_loop:
    # === Pass 1: B[i,j,k] = f(A[...]) ===
    movq    $1, %r9            # i = 1
.Lp1_i:
    cmpq    %r13, %r9
    jge     .Lp1_done

    movq    $1, %rbx           # j = 1
.Lp1_j:
    cmpq    %r13, %rbx
    jge     .Lp1_next_i

    movq    $1, %rcx           # k = 1
.Lp1_k:
    cmpq    %r13, %rcx
    jge     .Lp1_next_j

    # idx = (i*n + j)*n + k
    movq    %r9, %rax
    imulq   %r13, %rax       # i*n
    addq    %rbx, %rax       # i*n + j
    imulq   %r13, %rax       # (i*n+j)*n
    addq    %rcx, %rax       # idx

    # A base pointer
    leaq    (%r14, %rax, 8), %r8     # r8 = &A[idx]
    # B base pointer
    leaq    (%r15, %rax, 8), %r11    # r11 = &B[idx]

    # Load A values
    movsd   0(%r8), %xmm0              # A[i,j,k]

    # A[i+1,j,k]: offset +n*n*8
    leaq    (%r8, %r10, 1), %rax
    movsd   (%rax), %xmm1

    # A[i-1,j,k]: offset -n*n*8
    leaq    (%r8, %r10, -1), %rax
    movsd   (%rax), %xmm2

    # A[i,j+1,k]: offset +n*8
    leaq    (%r8, %r11, 1), %rax    # WRONG! r11 is B pointer now
    # I need to use n_bytes which was in r11, but r11 got overwritten.
    # Let me save n_bytes before overwriting r11.

    # This is the bug. Let me fix by saving n_bytes in a different register.

    # I'll just recompute n*8 when needed using r13.
    # For A[i,j+1,k]:
    movq    %r13, %rax
    shlq    $3, %rax
    leaq    (%r8, %rax, 1), %rax
    movsd   (%rax), %xmm3

    # A[i,j-1,k]: offset -n*8
    negq    %rax
    leaq    (%r8, %rax, 1), %rax
    movsd   (%rax), %xmm4

    # A[i,j,k+1]
    leaq    8(%r8), %rax
    movsd   (%rax), %xmm5

    # A[i,j,k-1]
    leaq    -8(%r8), %rax
    movsd   (%rax), %xmm6

    # Sum neighbors
    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    # 0.125 * sum + 0.25 * center
    mulsd   %xmm7, %xmm1
    mulsd   %xmm0, %xmm8
    addsd   %xmm8, %xmm1

    # Store to B[idx]
    movsd   %xmm1, 0(%r11)

    incq    %rcx
    jmp     .Lp1_k

.Lp1_next_j:
    incq    %rbx
    jmp     .Lp1_j

.Lp1_next_i:
    incq    %r9
    jmp     .Lp1_i

.Lp1_done:

    # === Pass 2: A[i,j,k] = f(B[...]) ===
    movq    $1, %r9            # i = 1
.Lp2_i:
    cmpq    %r13, %r9
    jge     .Lp2_done

    movq    $1, %rbx           # j = 1
.Lp2_j:
    cmpq    %r13, %rbx
    jge     .Lp2_next_i

    movq    $1, %rcx           # k = 1
.Lp2_k:
    cmpq    %r13, %rcx
    jge     .Lp2_next_j

    # idx = (i*n + j)*n + k
    movq    %r9, %rax
    imulq   %r13, %rax       # i*n
    addq    %rbx, %rax       # i*n + j
    imulq   %r13, %rax       # (i*n+j)*n
    addq    %rcx, %rax       # idx

    # B base pointer (input)
    leaq    (%r15, %rax, 8), %r8     # r8 = &B[idx]
    # A base pointer (output)
    leaq    (%r14, %rax, 8), %r11    # r11 = &A[idx]

    # Load B values
    movsd   0(%r8), %xmm0              # B[i,j,k]

    # B[i+1,j,k]
    leaq    (%r8, %r10, 1), %rax
    movsd   (%rax), %xmm1

    # B[i-1,j,k]
    leaq    (%r8, %r10, -1), %rax
    movsd   (%rax), %xmm2

    # B[i,j+1,k]
    movq    %r13, %rax
    shlq    $3, %rax
    leaq    (%r8, %rax, 1), %rax
    movsd   (%rax), %xmm3

    # B[i,j-1,k]
    negq    %rax
    leaq    (%r8, %rax, 1), %rax
    movsd   (%rax), %xmm4

    # B[i,j,k+1]
    leaq    8(%r8), %rax
    movsd   (%rax), %xmm5

    # B[i,j,k-1]
    leaq    -8(%r8), %rax
    movsd   (%rax), %xmm6

    # Sum neighbors
    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    # 0.125 * sum + 0.25 * center
    mulsd   %xmm7, %xmm1
    mulsd   %xmm0, %xmm8
    addsd   %xmm8, %xmm1

    # Store to A[idx]
    movsd   %xmm1, 0(%r11)

    incq    %rcx
    jmp     .Lp2_k

.Lp2_next_j:
    incq    %rbx
    jmp     .Lp2_j

.Lp2_next_i:
    incq    %r9
    jmp     .Lp2_i

.Lp2_done:

    # Decrement tsteps
    decq    %r12
    cmpq    $0, %r12
    jg      .Lt_loop

.Ldone:
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size heat3d, .-heat3d
