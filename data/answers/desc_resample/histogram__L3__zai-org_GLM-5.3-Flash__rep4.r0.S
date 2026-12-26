# histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64:  rdi = n, rsi = data, rdx = nbins, rcx = hist
# Zeroes hist[0..nbins-1], then for each value v in data increments hist[v].
# Uses AVX for the zeroing loop, scalar for counting (hist[v] with v = *data).

    .text
    .globl histogram
    .type histogram, @function
histogram:
    push %rbp
    mov  %rsp, %rbp
    push %r12                       # hist base pointer
    push %r13                       # n (element count)
    push %r14                       # current data pointer
    push %r15                       # current zero-fill pointer

    mov  %rcx, %r12                 # r12 = hist
    mov  %rdi, %r13                 # r13 = n
    mov  %rdx, %rax                 # rax = nbins (loop count for zeroing)
    lea  (%r12,%rdx,8), %r8         # r8 = one-past-end of hist
    mov  %r12, %r15                 # r15 = current hist fill pointer

    # ---- Zero hist[0 .. nbins-1] ----
    vpxor %xmm0, %xmm0, %xmm0       # zero vector
.Lzero_vec:
    lea  (%r15, %rax, 8), %r9       # r9 = hist_end - rax*8 (bytes remaining = rax*8)
    cmp  $16, %rax
    jb   .Lzero_tail_start          # fewer than 2 longs left -> scalar path
.Lzero_vec_loop:
    vmovups %xmm0, (%r15)           # store two zeroed longs
    add  $16, %r15
    sub  $2, %rax
    cmp  $16, %rax
    jae  .Lzero_vec_loop
.Lzero_tail_start:
    test %rax, %rax
    jz   .Lzero_done
    vmovsd %xmm0, (%r15)            # store the final single long
.Lzero_done:

    # ---- Counting pass ----
    test %r13, %r13
    jz   .Ldone
    mov  %rsi, %r14                 # r14 = data
.Lcount_loop:
    mov  (%r14), %rax               # rax = data[i], guaranteed in [0, nbins-1]
    incq (%r12,%rax,8)              # hist[v]++
    add  $8, %r14
    sub  $1, %r13
    jnz  .Lcount_loop

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
