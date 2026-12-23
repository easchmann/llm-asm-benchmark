    .text
    .globl histogram
# void histogram(long n, const long *data, long nbins, long *hist)
# Args: rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r13        # r13 = n
    movq %rsi, %rbx        # rbx = data
    movq %rdx, %r14        # r14 = nbins
    movq %rcx, %r15        # r15 = hist base (must stay fixed for counting!)

    # ---- Zero-fill hist[0 .. nbins-1] ----
    pxor %xmm0, %xmm0          # 16 bytes of zeros (SSE2)

    movq %r14, %rax
    shrq $1, %rax              # number of 2-element (16-byte) groups
    movq %r15, %rcx            # rcx = temporary zeroing write pointer
    je .Lzero_tail
.Lzero_loop:
    movdqu %xmm0, (%rcx)       # unaligned 16-byte zero store
    addq $16, %rcx
    decq %rax
    jne .Lzero_loop

.Lzero_tail:
    testq $1, %r14             # odd nbins -> one leftover element
    je .Lcount_init
    movq $0, (%rcx)

    # ---- Counting pass ----
.Lcount_init:
    leaq (%rbx,%r13,8), %r12   # r12 = one-past-end of data
.Lcount_loop:
    cmpq %r12, %rbx
    jae .Ldone
    movq (%rbx), %rdx          # rdx = data[i]  (bin index, 0 <= rdx < nbins)
    incq (%r15,%rdx,8)         # hist[data[i]]++
    addq $8, %rbx
    jmp .Lcount_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
