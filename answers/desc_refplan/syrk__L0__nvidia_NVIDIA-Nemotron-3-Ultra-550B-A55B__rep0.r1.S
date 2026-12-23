.section .text
.globl syrk
.type syrk, @function
syrk:
    .cfi_startproc
    pushq   %rbx                    # save callee-saved rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    movq    %rsi, %rbx              # rbx = m
    andq    $-4, %rbx               # rbx = m & -4 (multiple of 4)

    movq    %rdx, %r9               # r9 = C (current row of C)
    movq    %rcx, %r8               # r8 = A (row i of A)
    xorq    %rdx, %rdx              # rdx = i = 0

    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta

outer_loop_i:
    cmpq    %rdi, %rdx              # if i >= n break
    jge     end_outer

    movq    %rcx, %r10              # r10 = row j of A (starts at A)
    xorq    %r11, %r11              # r11 = j = 0

inner_loop_j:
    cmpq    %rdx, %r11              # if j > i break
    jg      end_inner

    # Dot product of row i (r8) and row j (r10) over k=0..m-1
    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator = 0
    xorq    %rax, %rax              # rax = k = 0

vector_loop:
    cmpq    %rbx, %rax              # if k >= m_rounded break
    jge     vector_loop_end

    vmovupd (%r8,%rax,8), %ymm3     # load 4 doubles from A[i][k]
    vmovupd (%r10,%rax,8), %ymm4    # load 4 doubles from A[j][k]
    vmulpd  %ymm4, %ymm3, %ymm3     # multiply
    vaddpd  %ymm3, %ymm2, %ymm2     # accumulate

    addq    $4, %rax                # k += 4
    jmp     vector_loop

vector_loop_end:
    # Reduce ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3   # high 128 bits
    vaddpd  %xmm3, %xmm2, %xmm2     # add high to low
    vhaddpd %xmm2, %xmm2, %xmm2     # horizontal add -> sum in low 64 bits

    # Scalar tail for k = rbx .. m-1
    movq    %rbx, %rax              # rax = k = m_rounded
scalar_loop:
    cmpq    %rsi, %rax              # if k >= m break
    jge     scalar_loop_end

    movsd   (%r8,%rax,8), %xmm3     # A[i][k]
    mulsd   (%r10,%rax,8), %xmm3    # *= A[j][k]
    addsd   %xmm3, %xmm2            # accumulate dot product

    incq    %rax
    jmp     scalar_loop

scalar_loop_end:
    # C[i][j] = beta * C[i][j] + alpha * dot
    movsd   (%r9,%r11,8), %xmm3     # load C[i][j]
    mulsd   %xmm1, %xmm3            # beta * C[i][j]
    mulsd   %xmm0, %xmm2            # alpha * dot
    addsd   %xmm2, %xmm3            # beta*C + alpha*dot
    movsd   %xmm3, (%r9,%r11,8)     # store back

    # Advance row j pointer by 8*m bytes
    leaq    (%r10,%rsi,8), %r10
    incq    %r11                    # j++
    jmp     inner_loop_j

end_inner:
    # Advance C row pointer by 8*n bytes
    leaq    (%r9,%rdi,8), %r9
    # Advance row i pointer by 8*m bytes
    leaq    (%r8,%rsi,8), %r8
    incq    %rdx                    # i++
    jmp     outer_loop_i

end_outer:
    popq    %rbx
    .cfi_def_cfa_offset 8
    vzeroupper
    ret
    .cfi_endproc

.size syrk, .-syrk
