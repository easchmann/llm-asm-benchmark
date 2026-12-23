# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments (SysV AMD64):
#   rdi = nrows
#   rsi = ncols   (unused directly, dimensions implied by CSR structure)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] (at entry) = y

    .text
    .globl spmv
    .type spmv, @function
spmv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Move arguments into callee-saved registers we control.
    mov     %rdi, %r12          # r12 = nrows
    mov     %rdx, %r13          # r13 = rowptr
    mov     %rcx, %r14          # r14 = col
    mov     %r8,  %rbx          # rbx = val
    mov     %r9,  %r15          # r15 = x
    mov     48(%rsp), %r10      # r10 = y  (5 pushes = 40 bytes, +8 for orig arg)

    xor     %r8, %r8            # r8 = i = 0

.row_loop:
    cmp     %r12, %r8
    jge     .done

    mov     (%r13,%r8,8), %rax       # rax = rowptr[i]   (start)
    mov     8(%r13,%r8,8), %rcx      # rcx = rowptr[i+1] (end)
    xorpd   %xmm0, %xmm0             # accumulator = 0.0

.inner_loop:
    cmp     %rcx, %rax
    jge     .store_y

    mov     (%r14,%rax,8), %rdx      # idx = col[j]
    movsd   (%rbx,%rax,8), %xmm1     # val[j]
    movsd   (%r15,%rdx,8), %xmm2     # x[idx]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %rax
    jmp     .inner_loop

.store_y:
    movsd   %xmm0, (%r10,%r8,8)
    inc     %r8
    jmp     .row_loop

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spmv, .-spmv
