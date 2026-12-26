    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# Arguments:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # r9 = n-2 (number of interior elements)
    leaq    -2(%rsi), %r9
    # r10 = &A[1], r11 = &B[1]
    leaq    8(%rdx), %r10
    leaq    8(%rcx), %r11

    # Main tsteps loop
    xorl    %r12d, %r12d
.Ltstep_loop:
    cmpq    %rdi, %r12
    jge     .Ldone

    # Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, for i=1..n-2
    movq    %r9, %r13           # r13 = interior count
    movq    %r10, %r14          # r14 = &A[1]
    movq    %r11, %r15          # r15 = &B[1]
    xorl    %eax, %eax          # i = 0

.Linner_b:
    cmpq    %r13, %rax
    jge     .Linner_b_done
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movsd   (%r14,%rax,8), %xmm0    # A[i]
    addsd   -8(%r14,%rax,8), %xmm0  # +A[i-1]
    addsd   8(%r14,%rax,8), %xmm0   # +A[i+1]
    divsd   .L3, %xmm0              # /3
    movsd   %xmm0, (%r15,%rax,8)    # B[i]
    incq    %rax
    jmp     .Linner_b
.Linner_b_done:

    # Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, for i=1..n-2
    movq    %r9, %r13
    movq    %r11, %r14          # r14 = &B[1]
    movq    %r10, %r15          # r15 = &A[1]
    xorl    %eax, %eax

.Linner_a:
    cmpq    %r13, %rax
    jge     .Linner_a_done
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movsd   (%r14,%rax,8), %xmm0    # B[i]
    addsd   -8(%r14,%rax,8), %xmm0  # +B[i-1]
    addsd   8(%r14,%rax,8), %xmm0   # +B[i+1]
    divsd   .L3, %xmm0              # /3
    movsd   %xmm0, (%r15,%rax,8)    # A[i]
    incq    %rax
    jmp     .Linner_a
.Linner_a_done:

    incq    %r12
    jmp     .Ltstep_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.L3:
    .double 3.0

    .text
.Lend:
    .size   jacobi1d, .Lend - jacobi1d
    .section .note.GNU-stack,"",@progbits
