.globl trmv
.text

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Setup frame pointer
    movq %rsp, %rbp
    subq $8, %rsp            # alignment

    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = L
    movq %rdx, %r14          # r14 = x 
    movq %rcx, %r15          # r15 = y

    xorq %rbx, %rbx          # i = 0

.Louter_loop:
    cmpq %r12, %rbx          # i >= n?
    jge .Ldone

    # Initialize y[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15,%rbx,8)

    xorq %rcx, %rcx          # j = 0

.Linner_loop:
    cmpq %rbx, %rcx          # j > i?
    jg .Lnext_i

    # Compute index = i*n + j
    movq %rbx, %rax          # i
    imulq %r12, %rax         # i*n
    addq %rcx, %rax          # i*n + j

    # Load L[i*n+j] and x[j]
    movsd (%r13,%rax,8), %xmm1
    movsd (%r14,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1       # L * x

    # Add to y[i]
    addsd (%r15,%rbx,8), %xmm1
    movsd %xmm1, (%r15,%rbx,8)

    incq %rcx                # j++
    jmp .Linner_loop

.Lnext_i:
    incq %rbx                # i++
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    movq %rbp, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
