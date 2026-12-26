.globl spmv
spmv:
    # System V x86-64: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col,
    # r8=val, r9=x, [rsp+8]=y
    mov 8(%rsp), %r10          # y
    push %rbp
    push %rbx

    xor %esi, %esi             # i = 0
.Louter:
    cmp %rdi, %rsi
    jge .Ldone

    mov (%rdx), %rax           # start = rowptr[i]
    mov 8(%rdx), %rbx          # end   = rowptr[i+1]
    add $8, %rdx               # rowptr++

    xorps %xmm0, %xmm0         # sum = 0.0
    cmp %rax, %rbx
    je .Lempty

    mov %rax, %r11             # k = start
.Linner:
    mov (%r8,%r11,8), %xmm1    # val[k]
    mov (%rcx,%r11,8), %rbp    # col[k]
    mov (%r9,%rbp,8), %xmm2    # x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r11
    cmp %rbx, %r11
    jl .Linner

.Lempty:
    movsd %xmm0, (%r10,%rsi,8) # y[i] = sum
    inc %rsi
    jmp .Louter

.Ldone:
    pop %rbx
    pop %rbp
    ret
