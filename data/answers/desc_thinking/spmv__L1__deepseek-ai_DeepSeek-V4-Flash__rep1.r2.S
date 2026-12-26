    .text
    .globl spmv
spmv:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rsp) = y

    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r10             # nrows
    mov    %rdx, %r11             # rowptr
    mov    %rcx, %r12             # col
    mov    %r8,  %r13             # val
    mov    %r9,  %r14             # x
    mov    48(%rsp), %r15         # y (after 5 pushes)

    xor    %eax, %eax             # i = 0
.Lrow:
    cmp    %r10, %rax
    jge    .done

    mov    (%r11,%rax,8), %rbx    # start = rowptr[i]
    mov    8(%r11,%rax,8), %rcx   # end   = rowptr[i+1]

    xorpd  %xmm0, %xmm0           # sum = 0.0

.Lelem:
    cmp    %rcx, %rbx
    jge    .store_row

    mov    (%r12,%rbx,8), %rdx    # col index
    movsd  (%r13,%rbx,8), %xmm1   # value
    mulsd  (%r14,%rdx,8), %xmm1   # * x[col]
    addsd  %xmm1, %xmm0
    inc    %rbx
    jmp    .Lelem

.store_row:
    movsd  %xmm0, (%r15,%rax,8)   # y[i] = sum
    inc    %rax
    jmp    .Lrow

.done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
