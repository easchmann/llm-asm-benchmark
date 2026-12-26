    .text
    .globl spmv
    .type spmv, @function

spmv:
    # rdi = nrows, rsi = nnz? No — just nrows, ncols
    # Standard SysV: args: rdi, rsi, rdx, rcx, r8, r9, then stack.
    # rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, and 8(%rsp)=y

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp               # align stack to 16 bytes after pushes

    mov     %rdi, %r12             # nrows
    mov     %rsi, %r13             # ncols (unused except maybe)
    mov     %rdx, %r14             # rowptr
    mov     %rcx, %r15             # col
    mov     %r8, %rbx              # val
    mov     %r9, %rcx              # x
    mov     48(%rsp), %r9          # y: 5 pushes + sub = 48 bytes

    xor     %eax, %eax             # row index i

.Lrow_loop:
    cmp     %r12, %rax
    jge     .Ldone

    mov     (%r14,%rax,8), %r10    # rowptr[i]
    mov     8(%r14,%rax,8), %r11   # rowptr[i+1]

    cmp     %r11, %r10
    jge     .Lzero_out

    # Prepare to loop over nonzeros
    mov     %r10, %rsi             # k = rowptr[i]
    vxorpd  %xmm0, %xmm0, %xmm0    # sum = 0.0

.Lnnz_loop:
    cmp     %r11, %rsi
    jge     .Lstore

    mov     (%r15,%rsi,8), %rdx    # col[k]
    vmovsd  (%rbx,%rsi,8), %xmm1   # val[k]
    vmovsd  (%rcx,%rdx,8), %xmm2   # x[col[k]]
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    inc     %rsi
    jmp     .Lnnz_loop

.Lstore:
    vmovsd  %xmm0, (%r9,%rax,8)
    jmp     .Lnext

.Lzero_out:
    movq    $0, (%r9,%rax,8)

.Lnext:
    inc     %rax
    jmp     .Lrow_loop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spmv, .-spmv
