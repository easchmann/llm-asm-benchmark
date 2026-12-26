.text
.globl trmm
.type trmm, @function

trmm:
    # Arguments (System V AMD64 ABI):
    # m    -> %rdi
    # n    -> %rsi
    # alpha-> %xmm0
    # A    -> %rdx
    # B    -> %rcx

    # Save all callee-saved registers we plan to use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Save alpha to memory
    subq    $16, %rsp

    movsd   %xmm0, 0(%rsp)       # store alpha on stack

    # Load arguments into callee-saved registers
    movq    %rdi, %r15           # r15 = m
    movq    %rsi, %r14           # r14 = n
    movq    %rdx, %r13           # r13 = A
    movq    %rcx, %r12           # r12 = B

    # If m <= 1, there is nothing to do
    cmpq    $1, %r15
    jle     .Ldone

    # Outer loop: i from 0 to m-2
    xorl    %r10d, %r10d         # r10 = i = 0

.Louter:
    # Check if i >= m-1, if so we're done
    decq    %r15                 # temporarily r15 = m-1
    cmpq    %r10, %r15
    jge     .Lrestore_m
    incq    %r15                 # restore m

    # Inner loop over j: 0 to n-1
    xorl    %r11d, %r11d         # r11 = j = 0

.Lj_loop:
    cmpq    %r14, %r11
    jge     .Lnext_i

    # Compute sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    xorpd   %xmm0, %xmm0         # xmm0 = 0.0 (sum)

    # Set up pointers for k = i+1
    # A[(i+1)*m + i]
    movq    %r10, %rax
    imulq   %r15, %rax           # rax = i * m
    addq    %r10, %rax           # rax = i*m + i
    addq    %r15, %rax           # rax = (i+1)*m + i
    addq    %r13, %rax           # rax = &A[i+1][i]

    # B[(i+1)*n + j]
    movq    %r10, %rcx
    imulq   %r14, %rcx           # rcx = i * n
    addq    %r11, %rcx           # rcx = i*n + j
    addq    %r14, %rcx           # rcx = (i+1)*n + j
    addq    %r12, %rcx           # rcx = &B[i+1][j]

    # Number of terms: m - 1 - i
    movq    %r15, %r8
    subq    %r10, %r8            # r8 = m - i
    decq    %r8                   # r8 = m - i - 1

    jle     .Lapply

.Lk_loop:
    movsd   (%rax), %xmm1        # xmm1 = A[k][i]
    movsd   (%rcx), %xmm2        # xmm2 = B[k][j]
    mulsd   %xmm2, %xmm1         # xmm1 = A[k][i] * B[k][j]
    addsd   %xmm1, %xmm0         # xmm0 += product

    addq    %r15, %rax           # next row in A
    addq    %r14, %rcx           # next row in B

    decq    %r8
    jne     .Lk_loop

.Lapply:
    # Load B[i][j]
    movq    %r10, %rax
    imulq   %r14, %rax           # rax = i * n
    addq    %r11, %rax           # rax = i*n + j
    addq    %r12, %rax           # rax = &B[i][j]

    movsd   (%rax), %xmm1        # xmm1 = B[i][j]
    addsd   %xmm0, %xmm1         # xmm1 = B[i][j] + sum
    mulsd   0(%rsp), %xmm1       # xmm1 = alpha * (B[i][j] + sum)
    movsd   %xmm1, (%rax)        # store back

    addq    $1, %r11
    jmp     .Lj_loop

.Lnext_i:
    addq    $1, %r10
    jmp     .Louter

.Lrestore_m:
    incq    %r15

.Ldone:
    addq    $16, %rsp

    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

.size trmm, .-trmm
