.globl syrk
.type syrk,@function
syrk:
    pushq   %rbx                    # callee-saved
    # rbx = m & -4  (vector loop limit in elements)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r9 = current row of C (starts at C, advances by 8*n)
    movq    %rdx, %r9
    # r8 = row i of A (starts at A, advances by 8*m)
    movq    %rcx, %r8
    # rdx = i (row index)
    xorq    %rdx, %rdx

.outer_loop:
    cmpq    %rdi, %rdx              # i < n ?
    jge     .done

    # inner loop over j = 0 .. i
    movq    %rcx, %r10              # r10 = row j of A (starts at A)
    xorq    %r11, %r11              # r11 = j

.inner_loop:
    cmpq    %rdx, %r11              # j <= i ?
    jg      .inner_done

    # dot product of row i (r8) and row j (r10)
    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator = 0
    xorq    %rax, %rax              # rax = k

.vec_loop:
    cmpq    %rbx, %rax              # k < m&-4 ?
    jge     .vec_done
    vmovupd (%r8,%rax,8), %ymm3     # load 4 doubles from A[i][k]
    vmovupd (%r10,%rax,8), %ymm4    # load 4 doubles from A[j][k]
    vmulpd  %ymm4, %ymm3, %ymm3     # multiply
    vaddpd  %ymm3, %ymm2, %ymm2     # accumulate
    addq    $4, %rax
    jmp     .vec_loop

.vec_done:
    # horizontal sum of ymm2 -> xmm2[0]
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # scalar tail k = m&-4 .. m-1
    movq    %rbx, %rax
.scalar_loop:
    cmpq    %rsi, %rax              # k < m ?
    jge     .scalar_done
    movsd   (%r8,%rax,8), %xmm3     # A[i][k]
    movsd   (%r10,%rax,8), %xmm4    # A[j][k]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %rax
    jmp     .scalar_loop

.scalar_done:
    # xmm2 = dot product; xmm0 = alpha; xmm1 = beta
    # C[i][j] = beta*C[i][j] + alpha*dot
    movsd   (%r9,%r11,8), %xmm3     # load C[i][j]
    mulsd   %xmm1, %xmm3            # beta * C[i][j]
    mulsd   %xmm0, %xmm2            # alpha * dot
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9,%r11,8)     # store C[i][j]

    # advance to next row j of A
    leaq    (%r10,%rsi,8), %r10     # r10 += 8*m
    incq    %r11                    # j++
    jmp     .inner_loop

.inner_done:
    # advance to next row i of C and A
    leaq    (%r9,%rdi,8), %r9       # r9 += 8*n
    leaq    (%r8,%rsi,8), %r8       # r8 += 8*m
    incq    %rdx                    # i++
    jmp     .outer_loop

.done:
    popq    %rbx
    vzeroupper
    ret
