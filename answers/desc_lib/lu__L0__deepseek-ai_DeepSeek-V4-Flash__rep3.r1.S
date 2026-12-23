    .text
    .globl lu
    .type lu, @function

lu:
    # rdi = n
    # rsi = A
    # rdx = ipiv
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r10        # r10 = n
    movq %rsi, %r11        # r11 = A
    movq %rdx, %r12        # r12 = ipiv

    xorl %r13d, %r13d      # r13 = info (0)

    xorl %r14d, %r14d      # r14 = k = 0

.Louter_loop:
    cmpq %r10, %r14
    jge .Ldone

    # k = r14
    movq %r14, %r15        # r15 = p = k
    movq %r14, %rbx
    incq %rbx              # rbx = i = k+1

    # Find pivot
    # load A[p*n + k] for comparison
    movq %r15, %rax
    imulq %r10, %rax
    addq %r14, %rax
    leaq (%r11,%rax,8), %rcx   # rcx = &A[p*n + k]
    movsd (%rcx), %xmm0
    andpd .Labsmask(%rip), %xmm0   # fabs(A[p*n+k])

.Lpivot_loop:
    cmpq %r10, %rbx
    jge .Lpivot_done

    # i = rbx
    movq %rbx, %rax
    imulq %r10, %rax
    addq %r14, %rax
    leaq (%r11,%rax,8), %rcx   # rcx = &A[i*n + k]
    movsd (%rcx), %xmm1
    andpd .Labsmask(%rip), %xmm1

    ucomisd %xmm0, %xmm1
    jbe .Lpivot_next

    movq %rbx, %r15          # p = i
    movapd %xmm1, %xmm0      # update max abs

.Lpivot_next:
    incq %rbx
    jmp .Lpivot_loop

.Lpivot_done:
    # ipiv[k] = p
    movq %r15, (%r12,%r14,8)

    # Check if A[p*n + k] == 0.0
    movq %r15, %rax
    imulq %r10, %rax
    addq %r14, %rax
    leaq (%r11,%rax,8), %rcx
    movsd (%rcx), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp .Lzero          # NaN -> zero branch? treat as zero for this logic
    jne .Lnonzero

.Lzero:
    # info = k+1 if info==0
    testq %r13, %r13
    jne .Lskip_pivot_update   # already info != 0
    leaq 1(%r14), %r13
    jmp .Lskip_pivot_update

.Lnonzero:
    # if (p != k) swap rows
    cmpq %r14, %r15
    je .Lno_swap

    # swap rows k and p
    xorl %eax, %eax      # j = 0

.Lswap_rows_loop:
    cmpq %r10, %rax
    jge .Lswap_rows_done

    # t = A[k*n + j]
    movq %r14, %rcx
    imulq %r10, %rcx
    addq %rax, %rcx
    leaq (%r11,%rcx,8), %rdx
    movsd (%rdx), %xmm0

    # A[k*n + j] = A[p*n + j]
    movq %r15, %rcx
    imulq %r10, %rcx
    addq %rax, %rcx
    leaq (%r11,%rcx,8), %rsi
    movsd (%rsi), %xmm1
    movsd %xmm1, (%rdx)

    # A[p*n + j] = t
    movsd %xmm0, (%rsi)

    incq %rax
    jmp .Lswap_rows_loop

.Lswap_rows_done:

.Lno_swap:
    # for i = k+1 .. n-1 : A[i*n + k] /= A[k*n + k]
    movq %r14, %rbx
    incq %rbx              # i = k+1

    # load pivot: A[k*n + k]
    movq %r14, %rax
    imulq %r10, %rax
    addq %r14, %rax
    leaq (%r11,%rax,8), %rcx
    movsd (%rcx), %xmm2

.Ldiv_loop:
    cmpq %r10, %rbx
    jge .Ldiv_done

    movq %rbx, %rax
    imulq %r10, %rax
    addq %r14, %rax
    leaq (%r11,%rax,8), %rcx
    movsd (%rcx), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, (%rcx)

    incq %rbx
    jmp .Ldiv_loop

.Ldiv_done:

.Lskip_pivot_update:
    # Update trailing submatrix
    # for i = k+1 .. n-1
    movq %r14, %rbx
    incq %rbx               # i = k+1

.Li_loop:
    cmpq %r10, %rbx
    jge .Lnext_k

    # A[i*n + k] and A[k*n + j]
    movq %rbx, %rax
    imulq %r10, %rax
    addq %r14, %rax
    leaq (%r11,%rax,8), %rcx
    movsd (%rcx), %xmm3     # factor = A[i*n + k]

    # for j = k+1 .. n-1
    movq %r14, %r9
    incq %r9                # j = k+1

.Lj_loop:
    cmpq %r10, %r9
    jge .Lnext_i

    # A[i*n + j] -= A[i*n + k] * A[k*n + j]
    movq %rbx, %rax
    imulq %r10, %rax
    addq %r9, %rax
    leaq (%r11,%rax,8), %rcx   # &A[i*n + j]

    movq %r14, %rax
    imulq %r10, %rax
    addq %r9, %rax
    leaq (%r11,%rax,8), %rdx   # &A[k*n + j]

    movsd (%rcx), %xmm4
    movsd (%rdx), %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm4, (%rcx)

    incq %r9
    jmp .Lj_loop

.Lnext_i:
    incq %rbx
    jmp .Li_loop

.Lnext_k:
    incq %r14
    jmp .Louter_loop

.Ldone:
    movq %r13, %rax         # return info

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF   # align for 8-byte loads
.size lu, .-lu
