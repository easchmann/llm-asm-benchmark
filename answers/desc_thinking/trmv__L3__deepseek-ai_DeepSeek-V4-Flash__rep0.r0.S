    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12           # r12 = n
    movq    %rsi, %r13           # r13 = L (base pointer)
    movq    %rdx, %r14           # r14 = x
    movq    %rcx, %r15           # r15 = y

    # For each i from 0 to n-1:
    #   y[i] = sum_{j=0..i} L[i*n + j] * x[j]
    xorq    %rbx, %rbx           # i = 0
.Li_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Compute row offset: i * n * 8
    imulq   %r12, %rbx           # rbx = i*n (but we'll restore later)
    leaq    (%r13,%rbx,8), %r8   # r8 = &L[i*n + 0]

    # Restore i value: add back i
    xorq    %rax, %rax           # accumulator for dot product
    movq    %rbx, %r9            # r9 = i*n
    movq    %rbx, %r10           # r10 = i*n (will be overwritten)
    # We know rbx = i*n, but i is not directly kept. We'll use a copy.

    # j loop from 0 to i
    xorq    %rcx, %rcx           # j = 0
    xorpd   %xmm0, %xmm0         # sum = 0.0
    # Compute i again: we have rbx = i*n, need i = rbx / n; we can save original i in rbp
    # Actually it's easier to keep i in rbp from the start
    # Let's restart more cleanly: use rbp for i

    # Redo: store i in rbp
    movq    %r12, %rbp
    # We already pushed rbp above, so it's fine
    # We'll fix by restoring original i value from rbp (but we haven't set it yet)
    # Let's adjust: We'll maintain i in rbp from the start.

    # ---------- Cleaner approach ----------
    # We'll redo with explicit i in rbp

    movq    %rdi, %rbp           # rbp = n
    xorq    %rbx, %rbx           # i = 0
.Li_loop2:
    cmpq    %rbp, %rbx
    jge     .Ldone

    # row address: L + i*n*8
    movq    %rbx, %r9
    imulq   %rbp, %r9            # r9 = i*n
    leaq    (%r13,%r9,8), %r8    # r8 = &L[i*n]

    # j loop 0..i
    xorq    %rcx, %rcx           # j = 0
    xorpd   %xmm0, %xmm0         # sum = 0.0
.Lj_loop:
    cmpq    %rbx, %rcx
    jg      .Lend_j

    # load L[i*n+j]
    movsd   (%r8,%rcx,8), %xmm1
    # load x[j]
    movsd   (%r14,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Lj_loop
.Lend_j:
    # store y[i]
    movsd   %xmm0, (%r15,%rbx,8)

    incq    %rbx
    jmp     .Li_loop2

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size trmv, .-trmv
