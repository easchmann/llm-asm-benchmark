# ------------------------------------------------------------------
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
# ------------------------------------------------------------------
.globl mvt
.type mvt, @function

.text

mvt:
    # prologue
    pushq   %rbp
    movq    %rsp, %rbp

    # preserve registers we use (callee-saved)
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # argument mapping (System V):
    #   rdi = n
    #   rsi = x1
    #   rdx = x2
    #   rcx = y_1
    #   r8  = y_2
    #   r9  = A

    # We will use:
    #   r10 = i
    #   r11 = j
    #   r12 = base pointer x1
    #   r13 = base pointer x2
    #   r14 = base pointer y_1
    #   r15 = base pointer y_2
    #   rbx = A (will keep in rbx)
    # use rdi for n throughout (also keep a copy)

    movq    %rsi, %r12          # x1
    movq    %rdx, %r13          # x2
    movq    %rcx, %r14          # y_1
    movq    %r8,  %r15          # y_2
    movq    %r9,  %rbx          # A
    movq    %rdi, %rax          # keep n in rax as loop bound

    # zero out r10 (i) for first loop
    xorq    %r10, %r10

.Lloop1_i:
    cmpq    %rax, %r10
    jge     .Lend_loop1

    # for this i, we process the sum: x1[i] += sum_j A[i*n+j] * y_1[j]
    # r11 = j
    xorq    %r11, %r11

    # load x1[i] into a register (we'll accumulate with AVX)
    movsd   (%r12,%r10,8), %xmm0

.Lloop1_j:
    cmpq    %rax, %r11
    jge     .Ldone_loop1_j

    # compute index = i*n + j
    movq    %r10, %rcx
    imulq   %rax, %rcx          # rcx = i*n
    addq    %r11, %rcx          # rcx = i*n + j

    # A[rcx]
    movsd   (%rbx,%rcx,8), %xmm1
    # y_1[j]
    movsd   (%r14,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1        # A * y1
    addsd   %xmm1, %xmm0        # add to accumulator

    incq    %r11
    jmp     .Lloop1_j

.Ldone_loop1_j:
    # store back to x1[i]
    movsd   %xmm0, (%r12,%r10,8)

    incq    %r10
    jmp     .Lloop1_i

.Lend_loop1:

    # Now second loop: x2[i] += sum_j A[j*n + i] * y_2[j]
    xorq    %r10, %r10

.Lloop2_i:
    cmpq    %rax, %r10
    jge     .Lend_loop2

    xorq    %r11, %r11

    movsd   (%r13,%r10,8), %xmm0   # x2[i]

.Lloop2_j:
    cmpq    %rax, %r11
    jge     .Ldone_loop2_j

    # index = j*n + i
    movq    %r11, %rcx
    imulq   %rax, %rcx          # rcx = j*n
    addq    %r10, %rcx          # rcx = j*n + i

    movsd   (%rbx,%rcx,8), %xmm1
    movsd   (%r15,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r11
    jmp     .Lloop2_j

.Ldone_loop2_j:
    movsd   %xmm0, (%r13,%r10,8)

    incq    %r10
    jmp     .Lloop2_i

.Lend_loop2:

    # epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
