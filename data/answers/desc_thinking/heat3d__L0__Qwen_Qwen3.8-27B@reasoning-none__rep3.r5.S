# x86-64 Linux, System V calling convention
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

.section .rodata
.LC_0125:
    .quad 0x3FC0000000000000    # 0.125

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

    # Precompute offsets in bytes
    # n*n*8 for i-direction
    movq    %r13, %rbx
    imulq   %r13, %rbx       # rbx = n*n
    movq    %rbx, %r10
    shlq    $3, %r10         # r10 = n*n*8 (bytes) - offset for i-direction

    # n*8 for j-direction
    movq    %r13, %r11
    shlq    $3, %r11         # r11 = n*8 (bytes) - offset for j-direction

    # Load constant 0.125
    movsd   .LC_0125, %xmm7    # xmm7 = 0.125

.Lt_loop:
    # === Pass 1: B[i,j,k] = 0.25*A[i,j,k] + 0.125*(sum of 6 neighbors) ===
    movq    $1, %r9            # i = 1
.Lp1_i:
    cmpq    %r13, %r9
    jge     .Lp1_done

    movq    $1, %rcx           # j = 1
.Lp1_j:
    cmpq    %r13, %rcx
    jge     .Lp1_next_i

    movq    $1, %rbx           # k = 1
.Lp1_k:
    cmpq    %r13, %rbx
    jge     .Lp1_next_j

    # idx = (i*n + j)*n + k
    movq    %r9, %rax
    imulq   %r13, %rax       # i*n
    addq    %rcx, %rax       # i*n + j
    imulq   %r13, %rax       # (i*n+j)*n
    addq    %rbx, %rax       # idx

    # A base pointer
    leaq    (%r14, %rax, 8), %r8     # r8 = &A[idx]

    # Load center: A[i,j,k]
    movsd   0(%r8), %xmm0

    # Load neighbors
    # A[i+1,j,k]
    movq    %r8, %rax
    addq    %r10, %rax
    movsd   (%rax), %xmm1

    # A[i-1,j,k]
    movq    %r8, %rax
    subq    %r10, %rax
    movsd   (%rax), %xmm2

    # A[i,j+1,k]
    movq    %r8, %rax
    addq    %r11, %rax
    movsd   (%rax), %xmm3

    # A[i,j-1,k]
    movq    %r8, %rax
    subq    %r11, %rax
    movsd   (%rax), %xmm4

    # A[i,j,k+1]
    leaq    8(%r8), %rax
    movsd   (%rax), %xmm5

    # A[i,j,k-1]
    leaq    -8(%r8), %rax
    movsd   (%rax), %xmm6

    # Sum of 6 neighbors
    addsd   %xmm1, %xmm2       # xmm2 = A[i+1] + A[i-1]
    addsd   %xmm3, %xmm4       # xmm4 = A[j+1] + A[j-1]
    addsd   %xmm5, %xmm6       # xmm6 = A[k+1] + A[k-1]
    addsd   %xmm4, %xmm2       # xmm2 = sum i-neighbors + sum j-neighbors
    addsd   %xmm6, %xmm2       # xmm2 = sum of all 6 neighbors

    # B = 0.125 * (sum of neighbors) + 0.25 * center
    #    = 0.125 * sum + 0.125 * 2 * center
    # = 0.125 * (sum + 2*center)
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1       # xmm1 = 2*center
    addsd   %xmm1, %xmm2       # xmm2 = sum + 2*center
    mulsd   %xmm7, %xmm2       # xmm2 = 0.125 * (sum + 2*center)

    # Store to B[idx]
    leaq    (%r15, %rax, 0), %rax  # rax is garbage, need to recompute idx for B
    # We need the same index for B
    # Recompute: we had idx in rax before, but it was overwritten
    # Let's compute B pointer from the same formula
    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rbx, %rax
    leaq    (%r15, %rax, 8), %rax
    movsd   %xmm2, (%rax)

    incq    %rbx
    jmp     .Lp1_k

.Lp1_next_j:
    incq    %rcx
    jmp     .Lp1_j

.Lp1_next_i:
    incq    %r9
    jmp     .Lp1_i

.Lp1_done:
    # === Pass 2: A[i,j,k] = 0.25*B[i,j,k] + 0.125*(sum of 6 B neighbors) ===
    movq    $1, %r9            # i = 1
.Lp2_i:
    cmpq    %r13, %r9
    jge     .Lp2_done

    movq    $1, %rcx           # j = 1
.Lp2_j:
    cmpq    %r13, %rcx
    jge     .Lp2_next_i

    movq    $1, %rbx           # k = 1
.Lp2_k:
    cmpq    %r13, %rbx
    jge     .Lp2_next_j

    # idx = (i*n + j)*n + k
    movq    %r9, %rax
    imulq   %r13, %rax       # i*n
    addq    %rcx, %rax       # i*n + j
    imulq   %r13, %rax       # (i*n+j)*n
    addq    %rbx, %rax       # idx

    # B base pointer
    leaq    (%r15, %rax, 8), %r8     # r8 = &B[idx]

    # Load center: B[i,j,k]
    movsd   0(%r8), %xmm0

    # Load neighbors
    # B[i+1,j,k]
    movq    %r8, %rax
    addq    %r10, %rax
    movsd   (%rax), %xmm1

    # B[i-1,j,k]
    movq    %r8, %rax
    subq    %r10, %rax
    movsd   (%rax), %xmm2

    # B[i,j+1,k]
    movq    %r8, %rax
    addq    %r11, %rax
    movsd   (%rax), %xmm3

    # B[i,j-1,k]
    movq    %r8, %rax
    subq    %r11, %rax
    movsd   (%rax), %xmm4

    # B[i,j,k+1]
    leaq    8(%r8), %rax
    movsd   (%rax), %xmm5

    # B[i,j,k-1]
    leaq    -8(%r8), %rax
    movsd   (%rax), %xmm6

    # Sum of 6 neighbors
    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm2
    addsd   %xmm6, %xmm2

    # A = 0.125 * (sum + 2*center)
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1       # xmm1 = 2*center
    addsd   %xmm1, %xmm2       # xmm2 = sum + 2*center
    mulsd   %xmm7, %xmm2       # xmm2 = 0.125 * (sum + 2*center)

    # Store to A[idx]
    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rbx, %rax
    leaq    (%r14, %rax, 8), %rax
    movsd   %xmm2, (%rax)

    incq    %rbx
    jmp     .Lp2_k

.Lp2_next_j:
    incq    %rcx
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
