.text
.globl gesummv
.type gesummv, @function
gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    # Save arguments in callee-saved registers / stack locals
    movq    %rdi, %r12          # n
    movq    %rcx, %r13          # A
    movq    %r8, %r14           # B
    movq    %r9, %rbx           # tmp
    movsd   %xmm0, -8(%rbp)     # alpha
    movsd   %xmm1, -16(%rbp)    # beta
    movq    16(%rbp), %r15      # x
    movq    24(%rbp), %r8       # y

    xorq    %rcx, %rcx          # i = 0
.Louter:
    cmpq    %r12, %rcx
    jge     .Ldone

    # Compute row pointers: A_row = A + i*n*8, B_row = B + i*n*8
    movq    %rcx, %rax
    imulq   %r12, %rax
    shlq    $3, %rax            # offset in bytes
    movq    %r13, %rsi
    addq    %rax, %rsi          # A_row
    movq    %r14, %rdi
    addq    %rax, %rdi          # B_row

    # Zero accumulators
    xorpd   %xmm0, %xmm0        # tmp accumulator
    xorpd   %xmm1, %xmm1        # y accumulator

    # Inner loop over j
    xorl    %edx, %edx          # j = 0
.Linner:
    cmpq    %r12, %rdx
    jge     .Linner_end

    movsd   (%r15,%rdx,8), %xmm2    # x[j]
    movsd   (%rsi,%rdx,8), %xmm3    # A_row[j]
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0            # tmp[i] += A[i*n+j]*x[j]

    movsd   (%rdi,%rdx,8), %xmm3    # B_row[j]
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1            # y[i] += B[i*n+j]*x[j]

    incq    %rdx
    jmp     .Linner
.Linner_end:

    # Store intermediate sums
    movsd   %xmm0, (%rbx,%rcx,8)    # tmp[i] = sumA
    movsd   %xmm1, (%r8,%rcx,8)     # y[i] = sumB

    # Final y[i] = alpha * tmp[i] + beta * y[i]
    movsd   -8(%rbp), %xmm2         # alpha
    movsd   -16(%rbp), %xmm3        # beta
    mulsd   %xmm0, %xmm2            # alpha * tmp[i]
    mulsd   %xmm1, %xmm3            # beta * y[i]
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r8,%rcx,8)     # store final y[i]

    incq    %rcx
    jmp     .Louter
.Ldone:

    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gesummv, .-gesummv
