/* x86-64 AT&T syntax, SysV ABI
 * long lu(long n, double *A, long *ipiv)
 *
 * Register usage:
 *   r12 = n
 *   r13 = A
 *   r14 = ipiv
 *   r15 = k            (outer loop column index)
 *   r8  = result (first zero column + 1, or 0)
 *   r11 = rowk = k*n   (element index of start of row k)
 *   r10 = diag = rowk+k (element index of A[k][k])
 *   rbx = p            (pivot row index)
 *   xmm6 = abs mask (sign bit clear mask), set once
 */

    .text
    .globl lu
    .type lu, @function
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # n
    mov %rsi, %r13          # A
    mov %rdx, %r14          # ipiv

    xor %r15, %r15          # k = 0
    xor %r8, %r8            # result = 0

    movabs $0x7fffffffffffffff, %rax
    movq   %rax, %xmm6      # xmm6 = abs mask (sign bit cleared), zero in high lane

.Louter:
    cmp %r15, %r12
    jle .Ldone

    mov  %r15, %r11
    imul %r12, %r11          # r11 = rowk = k*n

    lea (%r11,%r15), %r10    # r10 = diag = rowk + k

    movsd (%r13,%r10,8), %xmm0
    movapd %xmm0, %xmm1
    andpd  %xmm6, %xmm1      # xmm1 = abs(diag) = current maxval
    mov %r15, %rbx            # p = k

    mov %r15, %rsi             # i = k+1
    inc %rsi
    mov %r10, %rdx              # elem_ik accumulator, starts at diag
.Lpivot_loop:
    cmp %rsi, %r12
    jle .Lpivot_done
    add %r12, %rdx                # elem_ik += n
    movsd (%r13,%rdx,8), %xmm2
    andpd %xmm6, %xmm2
    comisd %xmm1, %xmm2
    jbe .Lpivot_next
    movapd %xmm2, %xmm1
    mov %rsi, %rbx
.Lpivot_next:
    inc %rsi
    jmp .Lpivot_loop
.Lpivot_done:

    mov %rbx, (%r14,%r15,8)    # ipiv[k] = p

    pxor %xmm3, %xmm3
    comisd %xmm3, %xmm1
    je .Lzero_case

    cmp %rbx, %r15
    je .Lafter_swap
    mov  %rbx, %rcx
    imul %r12, %rcx              # rowp = p*n
    xor %rax, %rax                # j = 0
.Lswap_loop:
    cmp %rax, %r12
    jle .Lafter_swap
    lea (%r11,%rax), %rsi
    lea (%rcx,%rax), %rdi
    movsd (%r13,%rsi,8), %xmm4
    movsd (%r13,%rdi,8), %xmm5
    movsd %xmm5, (%r13,%rsi,8)
    movsd %xmm4, (%r13,%rdi,8)
    inc %rax
    jmp .Lswap_loop
.Lafter_swap:

    movsd (%r13,%r10,8), %xmm0   # reload diag value (post swap)

    mov %r15, %rsi                 # i = k+1
    inc %rsi
    mov %r10, %rdx                  # elem_ik accumulator
    mov %r11, %rdi                   # row_i_start accumulator
.Lelim_row_loop:
    cmp %rsi, %r12
    jle .Lelim_done
    add %r12, %rdx
    add %r12, %rdi
    movsd (%r13,%rdx,8), %xmm2
    divsd %xmm0, %xmm2
    movsd %xmm2, (%r13,%rdx,8)

    mov %r15, %rcx                   # j = k+1
    inc %rcx
.Lelim_col_loop:
    cmp %rcx, %r12
    jle .Lelim_col_done
    lea (%r11,%rcx), %r9
    lea (%rdi,%rcx), %rax
    movsd (%r13,%r9,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%r13,%rax,8), %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, (%r13,%rax,8)
    inc %rcx
    jmp .Lelim_col_loop
.Lelim_col_done:
    inc %rsi
    jmp .Lelim_row_loop
.Lelim_done:
    jmp .Lincrement

.Lzero_case:
    test %r8, %r8
    jnz .Lincrement
    lea 1(%r15), %r8
    jmp .Lincrement

.Lincrement:
    inc %r15
    jmp .Louter

.Ldone:
    mov %r8, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size lu, .-lu
