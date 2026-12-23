    .text
    .globl spmv
    .type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# rdi = nrows
# rsi = ncols
# rdx = rowptr
# rcx = col
# r8  = val
# r9  = x
# 16(%rbp) = y   (after prologue)

spmv:
    # Prologue
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save arguments in callee-saved registers
    mov     %rdi, %rbx          # rbx = nrows
    mov     %rdx, %r12          # r12 = rowptr
    mov     %rcx, %r13          # r13 = col
    mov     %r8,  %r14          # r14 = val
    mov     %r9,  %r15          # r15 = x
    mov     16(%rbp), %rbp      # rbp = y   (now use rbp as y pointer)

    xor     %r9d, %r9d          # i = 0

row_loop:
    cmp     %rbx, %r9           # if (i >= nrows) done
    jge     .done

    # start = rowptr[i], end = rowptr[i+1]
    mov     (%r12,%r9,8), %r10  # r10 = start
    mov     8(%r12,%r9,8), %r11 # r11 = end

    # count = end - start
    mov     %r11, %rdi
    sub     %r10, %rdi          # rdi = count

    # j = start
    mov     %r10, %rax

    # scalar sum = 0.0
    vxorpd  %xmm4, %xmm4, %xmm4

    # Process blocks of 4 nonzeros
    mov     %rdi, %rcx
    shr     $2, %rcx            # rcx = number of 4‑element chunks
    je      .tail

    vxorpd  %ymm3, %ymm3, %ymm3 # vector accumulator = 0.0

chunk_loop:
    # Load 4 values of val[j..j+3]
    vmovupd (%r14,%rax,8), %ymm0

    # Load 4 column indices col[j..j+3]
    vmovdqu (%r13,%rax,8), %ymm1

    # Set mask to all ones in %ymm2
    vpcmpeqd %ymm2, %ymm2, %ymm2

    # Gather x[col[j]] for 4 indices
    vgatherqpd (%r15,%ymm1,8), %ymm2, %ymm2

    # Multiply values and add to vector accumulator
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3

    add     $4, %rax
    dec     %rcx
    jnz     chunk_loop

    # Reduce the 4 accumulated values to one double and add to scalar sum
    vextractf128 $0, %ymm3, %xmm0
    vextractf128 $1, %ymm3, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # both lanes contain the total
    vaddsd  %xmm0, %xmm4, %xmm4

tail:
    # Remaining (0..3) nonzeros
    mov     %rdi, %rcx
    and     $3, %rcx
    je      .store_result

tail_loop:
    vmovsd  (%r14,%rax,8), %xmm0 # val[j]
    mov     (%r13,%rax,8), %rdx  # col[j]
    vmovsd  (%r15,%rdx,8), %xmm1 # x[col[j]]
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    inc     %rax
    dec     %rcx
    jnz     tail_loop

store_result:
    vmovsd  %xmm4, (%rbp,%r9,8)  # y[i] = sum
    inc     %r9
    jmp     row_loop

.done:
    # Epilogue
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spmv, .-spmv
