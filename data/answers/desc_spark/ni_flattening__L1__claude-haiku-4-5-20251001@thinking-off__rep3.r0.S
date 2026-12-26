# x86-64 assembly implementation of ni_flattening
# void ni_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat

.global ni_flattening
.text
.align 16

ni_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = n, rsi = q, rdx = flat
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = q
    mov %rdx, %r14        # r14 = flat
    
    xor %r15, %r15        # r15 = i = 0
    
.loop:
    cmp %r12, %r15        # i < n?
    jge .done
    
    # Calculate base offset: 7*(i+2)*8 bytes
    mov %r15, %rax
    add $2, %rax          # i+2
    imul $56, %rax        # 7*8*(i+2)
    
    # Load pressures: offset 4*8 = 32 bytes within cell data
    movsd 32-56(%r13,%rax,1), %xmm0   # p[i-1] at 7*(i+1)*8 + 32
    movsd 32(%r13,%rax,1), %xmm1      # p[i] at 7*(i+2)*8 + 32
    movsd 32+56(%r13,%rax,1), %xmm2   # p[i+1] at 7*(i+3)*8 + 32
    movsd 32-112(%r13,%rax,1), %xmm3  # p[i-2] at 7*i*8 + 32
    movsd 32+112(%r13,%rax,1), %xmm4  # p[i+2] at 7*(i+4)*8 + 32
    
    # Load velocities: offset 1*8 = 8 bytes within cell data
    movsd 8(%r13,%rax,1), %xmm5       # u[i] at 7*(i+2)*8 + 8
    movsd 8+56(%r13,%rax,1), %xmm6    # u[i+1] at 7*(i+3)*8 + 8
    
    # Load gamma: offset 5*8 = 40 bytes within cell data
    movsd 40(%r13,%rax,1), %xmm7      # gamma[i] at 7*(i+2)*8 + 40
    
    # d1 = |p[i+1] - p[i-1]|
    movsd %xmm2, %xmm8
    subsd %xmm0, %xmm8
    andpd .LC_ABS_MASK(%rip), %xmm8
    
    # d2 = |p[i+2] - p[i-2]|
    movsd %xmm4, %xmm9
    subsd %xmm3, %xmm9
    andpd .LC_ABS_MASK(%rip), %xmm9
    
    # b = d1 / max(d2, 1e-99)
    movsd .LC_1e99(%rip), %xmm10
    maxsd %xmm10, %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    
    # z = d1 / (gamma[i] * p[i])
    movsd %xmm7, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm8, %xmm11
    divsd %xmm9, %xmm11
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .LC_085(%rip), %xmm9
    subsd %xmm10, %xmm9
    movsd .LC_010(%rip), %xmm3
    divsd %xmm3, %xmm9
    movsd .LC_1(%rip), %xmm3
    minsd %xmm3, %xmm9
    movsd .LC_0(%rip), %xmm3
    maxsd %xmm3, %xmm9
    
    # f = 1
    movsd .LC_1(%rip), %xmm12
    
    # if u[i+1] < u[i]
    ucomisd %xmm5, %xmm6
    jae .skip_if
    
    # f = max(a, min(1, (0.75 - z) / 0.50))
    movsd .LC_075(%rip), %xmm3
    subsd %xmm11, %xmm3
    movsd .LC_050(%rip), %xmm4
    divsd %xmm4, %xmm3
    movsd .LC_1(%rip), %xmm4
    minsd %xmm4, %xmm3
    maxsd %xmm9, %xmm3
    movsd %xmm3, %xmm12
    
.skip_if:
    # flat[i] = min(1, f)
    movsd .LC_1(%rip), %xmm3
    minsd %xmm3, %xmm12
    movsd %xmm12, (%r14,%r15,8)
    
    inc %r15
    jmp .loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC_0:         .double 0.0
.LC_1:         .double 1.0
.LC_085:       .double 0.85
.LC_010:       .double 0.10
.LC_075:       .double 0.75
.LC_050:       .double 0.50
.LC_1e99:      .double 1e-99
.LC_ABS_MASK:  .quad 0x7fffffffffffffff
               .quad 0x7fffffffffffffff
