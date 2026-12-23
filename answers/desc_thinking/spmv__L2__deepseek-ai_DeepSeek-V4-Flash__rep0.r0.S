.globl spmv

spmv:
    # System V: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val,
    #           r9=x, (rsp+8)=y
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp            # stack alignment

    mov     %rdi, %r12          # nrows
    mov     %rsi, %r13          # ncols
    mov     %rdx, %r14          # rowptr
    mov     %rcx, %r15          # col
    mov     %r8, %rbx           # val
    mov     %r9, %rbp           # x
    mov     72(%rsp), %rax      # y (after pushes and sub)

    xor     %esi, %esi          # row index = 0
.Lrow_loop:
    cmp     %r12, %rsi
    jge     .Ldone

    # row_ptr_cur = rowptr[row]
    mov     (%r14,%rsi,8), %rdi
    # row_ptr_next = rowptr[row+1]
    mov     8(%r14,%rsi,8), %r9

    xorps   %xmm0, %xmm0        # accumulator = 0.0

    # iterate over nonzeros
    mov     %rdi, %rcx          # idx = start
.Lcol_loop:
    cmp     %r9, %rcx
    jge     .Lacc_done

    # col_index = col[idx]
    mov     (%r15,%rcx,8), %rdx
    # val = val[idx]
    movsd   (%rbx,%rcx,8), %xmm1
    # x[col_index]
    movsd   (%rbp,%rdx,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    inc     %rcx
    jmp     .Lcol_loop

.Lacc_done:
    movsd   %xmm0, (%rax,%rsi,8)  # y[row] = acc

    inc     %rsi
    jmp     .Lrow_loop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .note.GNU-stack,"",@progbits
