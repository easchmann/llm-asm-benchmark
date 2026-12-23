    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# edi = n
# esi = m
# xmm0 = alpha
# xmm1 = beta
# rcx = C
# r8 = A

syrk:
    .cfi_startproc

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movslq  %edi, %rbx          # n
    movslq  %esi, %rbp          # m

    movq    %rcx, %r12          # C
    movq    %r8, %r13           # A

    movsd   %xmm0, %xmm13       # alpha
    movsd   %xmm1, %xmm12       # beta

    # Strides
    leaq    (,%rbx, 8), %r14    # r14 = 8*n
    leaq    (,%rbp, 8), %r15    # r15 = 8*m

    xorq    %r9, %r9            # i = 0

i_loop:
    cmpq    %rbx, %r9
    jge     .done

    # ---------------- Phase 1: C[i, 0:i] *= beta ----------------
    # rax = &C[i, 0]
    movq    %r9, %rax
    imulq   %r14, %rax
    addq    %r12, %rax

    xorq    %rcx, %rcx          # j = 0
p1_loop:
    cmpq    %r9, %rcx
    jg      .p1_done            # j > i

    movsd   (%rax), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, (%rax)

    addq    $8, %rax            # next element
    incq    %rcx                # j++
    jmp     p1_loop

.p1_done:

    # ---------------- Phase 2 ----------------
    # Outer loop k
    xorq    %rdx, %rdx          # k = 0

k_loop:
    cmpq    %rbp, %rdx
    jge     .i_next

    # Load A[i, k], multiply by alpha
    # rax = &A[i, 0]
    movq    %r9, %rax
    imulq   %r15, %rax
    addq    %r13, %rax
    movsd   (%rax, %rdx, 8), %xmm14 # A[i, k]
    mulsd   %xmm13, %xmm14          # alpha * A[i, k]

    # Inner loop j
    # rcx = &C[i, 0]
    movq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r12, %rcx

    # rbx = &A[0, k] (Fixed A column pointer)
    leaq    (%r13, %rdx, 8), %rbx   # r8 = &A[0, k]

    movq    %r9, %r10               # j = i
    leaq    (%rcx, %r10, 8), %r11   # r11 = &C[i, i]
    movq    %r9, %r8                # j = i
    imulq   %r15, %r8
    addq    %rbx, %r8               # r8 = &A[i, k]

    # Iterate j from i down to 0
j_loop:
    cmpq    $0, %r8                 # Wait, r8 is address.
    # Use r10 as counter (j)
    
    # C[i, j]
    movsd   (%r11), %xmm0

    # A[j, k]
    movsd   (%r8), %xmm15

    # x = alpha * A[i, k] * A[j, k]
    mulsd   %xmm14, %xmm15

    # C[i, j] += x
    addsd   %xmm15, %xmm0
    movsd   %xmm0, (%r11)

    # Update pointers
    subq    $8, %r11            # C ptr -= 8
    subq    %r15, %r8           # A ptr -= 8*m

    subq    $1, %r10            # j--
    cmpq    $0, %r10
    jge     j_loop              # if j >= 0 continue

.k_next:
    incq    %rdx                # k++
    jmp     k_loop

.i_next:
    incq    %r9                # i++
    jmp     i_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .cfi_endproc
