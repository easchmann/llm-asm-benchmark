.code64
.globl spmv
.type spmv, @function
.text
spmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    # 7 pushes = 56 bytes
    # [rsp+56] = return address
    # [rsp+64] = y

    movq  64(%rsp), %r10    # y
    movq  %rdi, %r11        # nrows
    movq  %rdx, %r12        # rowptr
    movq  %rcx, %r13        # col
    movq  %r8,  %r14        # val
    movq  %r9,  %r15        # x

    xorl  %ebx, %ebx        # i = 0

.row_loop:
    cmpq  %rbx, %r11
    jge   .done

    movq  (%r12,%rbx,8), %rax       # start = rowptr[i]
    movq  8(%r12,%rbx,8), %rcx      # end   = rowptr[i+1]
    subq  %rax, %rcx                # count = end - start

    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3

    movq  %rax, %rsi                # k = start

    movq  %rcx, %r9
    andq  $3, %r9                   # tail = count % 4
    shrq  $2, %rcx                  # count /= 4

    testq %rcx, %rcx
    jz    .tail

.unrolled:
    movq  (%r13,%rsi,8), %rax       # col[k]
    movq  8(%r13,%rsi,8), %r8       # col[k+1]
    movq  16(%r13,%rsi,8), %rdx     # col[k+2]
    movq  24(%r13,%rsi,8), %rdi     # col[k+3]

    movsd (%r15,%rax,8), %xmm4      # x[col[k]]
    movsd (%r15,%r8,8),  %xmm5      # x[col[k+1]]
    movsd (%r15,%rdx,8), %xmm6      # x[col[k+2]]
    movsd (%r15,%rdi,8), %xmm7      # x[col[k+3]]

    movsd (%r14,%rsi,8),   %xmm8
    movsd 8(%r14,%rsi,8),  %xmm9
    movsd 16(%r14,%rsi,8), %xmm10
    movsd 24(%r14,%rsi,8), %xmm11

    mulsd %xmm8,  %xmm4
    mulsd %xmm9,  %xmm5
    mulsd %xmm10, %xmm6
    mulsd %xmm11, %xmm7

    addsd %xmm4, %xmm0
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm2
    addsd %xmm7, %xmm3

    addq  $4, %rsi
    decq  %rcx
    jnz   .unrolled

.tail:
    testq %r9, %r9
    jz    .inner_done

.tail_loop:
    movq  (%r13,%rsi,8), %rax
    movsd (%r15,%rax,8), %xmm4
    movsd (%r14,%rsi,8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0

    incq  %rsi
    decq  %r9
    jnz   .tail_loop

.inner_done:
    addpd %xmm1, %xmm0
    addpd %xmm3, %xmm2
    addpd %xmm2, %xmm0
    movsd %xmm0, (%r10,%rbx,8)

    incq  %rbx
    jmp   .row_loop

.done:
    popq  %r11
    popq  %r10
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
.size spmv, .-spmv
