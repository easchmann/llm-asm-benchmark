.text
.globl spark_flattening
.type spark_flattening,@function

# double *flat buffer for f values on stack, size (n+2)*8
# f_j computed for j = -1 .. n  (n+2 values), stored at buf[j+1]

spark_flattening:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    push %rdx

    # rdi = n, rsi = q, rdx = flat
    mov %rdi, %r12          # n
    mov %rsi, %r13          # q
    mov %rdx, %r14          # flat

    # allocate stack buffer: (n+2)*8 bytes, aligned
    mov %r12, %rax
    add $2, %rax
    shl $3, %rax
    add $15, %rax
    and $-16, %rax
    sub %rax, %rsp
    mov %rsp, %r15          # buf base; buf[k] corresponds to f_{k-1}, k=0..n+1

    movsd .Leta(%rip), %xmm8      # eta = 1e-99
    movsd .Lc85(%rip), %xmm9      # 0.85
    movsd .Lc75(%rip), %xmm10     # 0.75
    movsd .Lc25(%rip), %xmm11     # 0.25
    movsd .Lone(%rip), %xmm12     # 1.0
    movsd .Lzero(%rip), %xmm13    # 0.0
    movsd .Linv10(%rip), %xmm14   # 1/(0.85-0.75) = 10.0
    movsd .Linv2(%rip), %xmm15    # 1/(0.75-0.25) = 2.0

    # loop j from -1 to n inclusive, compute f_j into buf[j+1]
    mov $-1, %rbx            # j
.Lf_loop:
    cmp %r12, %rbx
    jg .Lf_done

    # compute row index = j+3 for cell j, etc.
    # pointers to cell rows: jm2=j-2,jm1=j-1,j0=j,jp1=j+1,jp2=j+2 (row = cellindex+3)
    lea 3(%rbx), %rax        # row for j (j+3)
    # base address of row r: q + r*56
    # compute addresses for rows (j-2+3)=j+1 ... (j+2+3)=j+5
    lea 1(%rbx), %rcx        # row jm2 = j+1
    imul $56, %rcx, %rdx
    lea (%r13,%rdx), %r8     # addr row jm2

    lea 2(%rbx), %rcx        # row jm1 = j+2
    imul $56, %rcx, %rdx
    lea (%r13,%rdx), %r9     # addr row jm1

    imul $56, %rax, %rdx     # rax = j+3 = row j0
    lea (%r13,%rdx), %r10    # addr row j0

    lea 4(%rbx), %rcx        # row jp1 = j+4
    imul $56, %rcx, %rdx
    lea (%r13,%rdx), %r11    # addr row jp1

    lea 5(%rbx), %rcx        # row jp2 = j+5
    imul $56, %rcx, %rdx
    lea (%r13,%rdx), %rbp    # addr row jp2

    # load pressures: offset 4*8=32 bytes
    movsd 32(%r8), %xmm0      # p_{j-2}
    movsd 32(%r9), %xmm1      # p_{j-1}
    movsd 32(%r10), %xmm2     # p_j
    movsd 32(%r11), %xmm3     # p_{j+1}
    movsd 32(%rbp), %xmm4     # p_{j+2}

    # deltap = |p_{j+1} - p_{j-1}|
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    andpd .Labs(%rip), %xmm5   # xmm5 = deltap

    # denom = |p_{j+2}-p_{j-2}|, max with eta
    movsd %xmm4, %xmm6
    subsd %xmm0, %xmm6
    andpd .Labs(%rip), %xmm6
    maxsd %xmm8, %xmm6         # xmm6 = denom

    # b_j = deltap/denom
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7         # xmm7 = b_j

    # gamma_j, p_j -> Z_j = deltap/(gamma*p)
    movsd 40(%r10), %xmm0      # gamma_j
    mulsd %xmm2, %xmm0         # gamma*p
    movsd %xmm5, %xmm1
    divsd %xmm0, %xmm1         # xmm1 = Z_j

    # a_j = max(0, min(1, (0.85-b_j)*10))
    movsd %xmm9, %xmm2
    subsd %xmm7, %xmm2         # 0.85-b_j
    mulsd %xmm14, %xmm2
    minsd %xmm12, %xmm2
    maxsd %xmm13, %xmm2        # xmm2 = a_j

    # cond: u_{j+1} < u_{j-1}  (offset 8 bytes = xvel)
    movsd 8(%r11), %xmm3       # u_{j+1}
    movsd 8(%r9), %xmm4        # u_{j-1}
    comisd %xmm4, %xmm3
    jb .Lcond_true

    # else f_j = 1.0
    movsd %xmm12, %xmm0
    jmp .Lstore_f

.Lcond_true:
    # term = max(a_j, min(1, (0.75-Z_j)*2))
    movsd %xmm10, %xmm5
    subsd %xmm1, %xmm5         # 0.75-Z_j
    mulsd %xmm15, %xmm5
    minsd %xmm12, %xmm5
    maxsd %xmm2, %xmm5         # xmm5 = f_j
    movsd %xmm5, %xmm0

.Lstore_f:
    lea 1(%rbx), %rax          # index into buf = j+1
    lea (%r15,%rax,8), %rcx
    movsd %xmm0, (%rcx)

    inc %rbx
    jmp .Lf_loop

.Lf_done:
    # now compute flat[i] = min(f_{i-1}, f_i, f_{i+1}) = min(buf[i], buf[i+1], buf[i+2])
    xor %rbx, %rbx             # i = 0
.Lout_loop:
    cmp %r12, %rbx
    jge .Lout_done

    lea (%r15,%rbx,8), %rax
    movsd (%rax), %xmm0        # buf[i]
    movsd 8(%rax), %xmm1       # buf[i+1]
    movsd 16(%rax), %xmm2      # buf[i+2]
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0

    lea (%r14,%rbx,8), %rax
    movsd %xmm0, (%rax)

    inc %rbx
    jmp .Lout_loop

.Lout_done:
    pop %rdx
    pop %rsi
    pop %rdi
    mov %rsp, %rax
    # restore stack pointer properly: we need to deallocate our buffer
    # recompute allocation size and add back
    mov %r12, %rcx
    add $2, %rcx
    shl $3, %rcx
    add $15, %rcx
    and $-16, %rcx
    add %rcx, %rsp

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 16
.Labs:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 8
.Leta:    .double 1.0e-99
.Lc85:    .double 0.85
.Lc75:    .double 0.75
.Lc25:    .double 0.25
.Lone:    .double 1.0
.Lzero:   .double 0.0
.Linv10:  .double 10.0
.Linv2:   .double 2.0
