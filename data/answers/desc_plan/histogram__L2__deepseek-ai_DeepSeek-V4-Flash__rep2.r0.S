    .text
    .globl histogram

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %r12          # r12 = data
    movq %rdi, %r13          # r13 = n
    movq %rdx, %r14          # r14 = nbins
    movq %rcx, %r15          # r15 = hist

    # --- Step 1: zero the histogram ---
    xorl %ebx, %ebx          # rbx = index i

    # If nbins >= 2, use SSE2 to zero 2 longs at a time
    cmpq $2, %r14
    jl  .Lzero_scalar_pre

    pxor %xmm0, %xmm0        # zero xmm0

.Lzero_vec_loop:
    movq %rbx, %rax
    addq $2, %rax            # check if we have at least 2 more
    cmpq %r14, %rax
    jg  .Lzero_vec_done

    movdqu %xmm0, (%r15,%rbx,8)
    addq $2, %rbx
    jmp .Lzero_vec_loop

.Lzero_vec_done:
    cmpq %r14, %rbx
    jge .Lzero_done

.Lzero_scalar_pre:
    # scalar remainder (0 or 1 elements)
    cmpq %r14, %rbx
    jge .Lzero_done
    movq $0, (%r15,%rbx,8)
    incq %rbx

.Lzero_done:

    # --- Step 2: main counting loop ---
    xorl %eax, %eax          # rax = data index i = 0

.Lcount_loop:
    cmpq %r13, %rax
    jge .Lcount_done

    movq (%r12,%rax,8), %rdx  # load data[i]
    incq (%r15,%rdx,8)        # hist[data[i]]++
    incq %rax
    jmp .Lcount_loop

.Lcount_done:

    # epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
