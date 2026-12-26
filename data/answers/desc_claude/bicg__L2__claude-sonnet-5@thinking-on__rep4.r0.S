.text
.globl bicg
.type bicg, @function
bicg:
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [8(%rsp)] = r
    mov 8(%rsp), %r11        # r11 = r pointer (7th arg, on stack)
    push %r12

    # zero s[0..m-1]
    xor %rax, %rax
.Lzero_loop:
    cmp %rdi, %rax
    jge .Lzero_done
    movq $0, (%rcx,%rax,8)
    inc %rax
    jmp .Lzero_loop
.Lzero_done:

    xor %r10, %r10            # i = 0
.Louter:
    cmp %rsi, %r10
    jge .Lend

    mov %r10, %rax
    imul %rdi, %rax            # rax = i*m
    lea (%rdx,%rax,8), %rax    # rax = A + i*m*8  (pointer to row i)

    movsd (%r11,%r10,8), %xmm1 # xmm1 = r[i]
    pxor %xmm0, %xmm0          # accumulator for q[i]

    xor %r12, %r12             # j = 0
.Linner:
    cmp %rdi, %r12
    jge .Linner_done

    movsd (%rax,%r12,8), %xmm2    # xmm2 = A[i,j]
    movsd (%r9,%r12,8), %xmm3     # xmm3 = p[j]
    mulsd %xmm2, %xmm3            # xmm3 = p[j] * A[i,j]
    addsd %xmm3, %xmm0            # accumulate into q[i]

    movsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4             # xmm4 = A[i,j] * r[i]
    movsd (%rcx,%r12,8), %xmm5     # xmm5 = s[j]
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rcx,%r12,8)     # s[j] += A[i,j]*r[i]

    inc %r12
    jmp .Linner
.Linner_done:
    movsd %xmm0, (%r8,%r10,8)      # q[i] = accumulator
    inc %r10
    jmp .Louter
.Lend:
    pop %r12
    ret
.size bicg, .-bicg
