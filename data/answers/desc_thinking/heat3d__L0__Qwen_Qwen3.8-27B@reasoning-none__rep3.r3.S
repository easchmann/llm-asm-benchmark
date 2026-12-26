# x86-64 Linux, System V calling convention
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

.text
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

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r12   # tsteps
    movq    %rsi, %r13   # n
    movq    %rdx, %r14   # A
    movq    %rcx, %r15   # B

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
    shlq    $3, %r11         # r11 = n*8 (byte offset for +1 in j)
    # nn_bytes = n*n*8
    movq    %rbx, %r10
    shlq    $3, %r10         # r10 = n*n*8 (byte offset for +1 in i)

    # Load constants
    # 0.125 = 0x3FC0000000000000
    movq    $0x3FC0000000000000, %rax
    movsd   (%rax), %xmm7
    # 0.25 = 0x3FE0000000000000
    movq    $0x3FE0000000000000, %rax
    movsd   (%rax), %xmm8

.Lt_loop:
    # === Pass 1: B[i,j,k] = f(A[...]) ===
    movq    $1, %r9          # i = 1
.Lp1_i:
    cmpq    %r13, %r9
    jge     .Lp1_done

    movq    $1, %r8          # j = 1
.Lp1_j:
    cmpq    %r13, %r8
    jge     .Lp1_next_i

    movq    $1, %r10         # k = 1
.Lp1_k:
    cmpq    %r13, %r10
    jge     .Lp1_next_j

    # idx = (i*n + j)*n + k
    movq    %r9, %rax
    imulq   %r13, %rax       # i*n
    addq    %r8, %rax        # i*n + j
    imulq   %r13, %rax       # (i*n+j)*n
    addq    %r10, %rax       # idx = (i*n+j)*n + k

    # A base pointer for this idx
    leaq    (%r14, %rax, 8), %rcx    # rcx = &A[idx]

    # B base pointer for this idx
    leaq    (%r15, %rax, 8), %rdx    # rdx = &B[idx]

    # Load A values relative to rcx
    # A[i,j,k] center: offset 0
    # A[i+1,j,k]: offset +n*n elements = +r10 bytes
    # A[i-1,j,k]: offset -n*n elements = -r10 bytes
    # A[i,j+1,k]: offset +n elements = +r11 bytes
    # A[i,j-1,k]: offset -n elements = -r11 bytes
    # A[i,j,k+1]: offset +1 element = +8 bytes
    # A[i,j,k-1]: offset -1 element = -8 bytes

    movsd   0(%rcx), %xmm0           # center A[i,j,k]
    movsd   (%rcx, %r10, 1), %xmm1   # A[i+1,j,k]
    negq    %r10
    movsd   (%rcx, %r10, 1), %xmm2   # A[i-1,j,k]
    movq    %rbx, %r10
    shlq    $3, %r10                 # restore r10
    movsd   (%rcx, %r11, 1), %xmm3   # A[i,j+1,k]
    negq    %r11
    movsd   (%rcx, %r11, 1), %xmm4   # A[i,j-1,k]
    movq    %r13, %r11
    shlq    $3, %r11                 # restore r11
    movsd   8(%rcx), %xmm5           # A[i,j,k+1]
    movsd   -8(%rcx), %xmm6          # A[i,j,k-1]

    # Sum of 6 neighbors
    addsd   %xmm2, %xmm1       # (A[i+1]+A[i-1])
    addsd   %xmm4, %xmm3       # (A[j+1]+A[j-1])
    addsd   %xmm6, %xmm5       # (A[k+1]+A[k-1])
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1       # sum of 6 neighbors

    # 0.125 * sum
    mulsd   %xmm7, %xmm1       # xmm7 = 0.125

    # 0.25 * center
    mulsd   %xmm0, %xmm8       # xmm8 = 0.25, result in xmm8

    # result = 0.125*sum + 0.25*center
    addsd   %xmm8, %xmm1

    # Store to B[idx]
    movsd   %xmm1, 0(%rdx)

    incq    %r10
    jmp     .Lp1_k

.Lp1_next_j:
    incq    %r8
    jmp     .Lp1_j

.Lp1_next_i:
    incq    %r9
    jmp     .Lp1_i

.Lp1_done:

    # === Pass 2: A[i,j,k] = f(B[...]) ===
    movq    $1, %r9          # i = 1
.Lp2_i:
    cmpq    %r13, %r9
    jge     .Lp2_done

    movq    $1, %r8          # j = 1
.Lp2_j:
    cmpq    %r13, %r8
    jge     .Lp2_next_i

    movq    $1, %r10         # k = 1
.Lp2_k:
    cmpq    %r13, %r10
    jge     .Lp2_next_j

    # idx = (i*n + j)*n + k
    movq    %r9, %rax
    imulq   %r13, %rax       # i*n
    addq    %r8, %rax        # i*n + j
    imulq   %r13, %rax       # (i*n+j)*n
    addq    %r10, %rax       # idx

    # B base pointer for this idx (input)
    leaq    (%r15, %rax, 8), %rcx    # rcx = &B[idx]

    # A base pointer for this idx (output)
    leaq    (%r14, %rax, 8), %rdx    # rdx = &A[idx]

    # Load B values relative to rcx
    movsd   0(%rcx), %xmm0           # center B[i,j,k]
    movsd   (%rcx, %r10, 1), %xmm1   # B[i+1,j,k]
    negq    %r10
    movsd   (%rcx, %r10, 1), %xmm2   # B[i-1,j,k]
    movq    %rbx, %r10
    shlq    $3, %r10                 # restore r10
    movsd   (%rcx, %r11, 1), %xmm3   # B[i,j+1,k]
    negq    %r11
    movsd   (%rcx, %r11, 1), %xmm4   # B[i,j-1,k]
    movq    %r13, %r11
    shlq    $3, %r11                 # restore r11
    movsd   8(%rcx), %xmm5           # B[i,j,k+1]
    movsd   -8(%rcx), %xmm6          # B[i,j,k-1]

    # Sum of 6 neighbors
    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    # 0.125 * sum
    mulsd   %xmm7, %xmm1

    # 0.25 * center
    mulsd   %xmm0, %xmm8

    # result
    addsd   %xmm8, %xmm1

    # Store to A[idx]
    movsd   %xmm1, 0(%rdx)

    incq    %r10
    jmp     .Lp2_k

.Lp2_next_j:
    incq    %r8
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
