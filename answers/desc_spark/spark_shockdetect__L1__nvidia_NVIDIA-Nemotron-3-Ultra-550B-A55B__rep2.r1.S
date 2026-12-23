.section .rodata
.align 16
LC_half:       .double 0.5
LC_point1:     .double 0.1
LC_abs_mask:   .quad 0x7fffffffffffffff
LC_sign_mask:  .quad 0x8000000000000000

.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # Prologue: save callee-saved registers and set up frame
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n
    # rsi = q
    # xmm0 = tiny
    # rdx = shock

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = q
    movq    %rdx, %r8           # r8 = shock (keep in caller-saved for now)
    movsd   %xmm0, -8(%rbp)     # store tiny on stack

    # Allocate temporary array for c (size = (n+2) doubles, 32-byte aligned)
    leaq    2(%r12), %rax       # n+2
    salq    $3, %rax            # (n+2)*8 bytes
    addq    $31, %rax
    andq    $-32, %rax          # align up to 32 bytes
    movq    %rax, %r14          # r14 = allocation size (saved in callee-saved)
    subq    %rax, %rsp
    movq    %rsp, %r15          # r15 = c_base

    # ---------------------------------------------------------
    # First loop: compute c[j] for j = -1 .. n (k = 0 .. n+1)
    # ---------------------------------------------------------
    movq    %r13, %r10          # r10 = q_cell pointer (starts at q, cell -1)
    movq    %r15, %r11          # r11 = c_ptr (starts at c_base)
    leaq    2(%r12), %rcx       # rcx = n+2 (loop count)
    movsd   -8(%rbp), %xmm14    # xmm14 = tiny

.Lcompute_c:
    movsd   (%r10), %xmm0       # rho
    movsd   32(%r10), %xmm1     # pressure (offset 4*8=32)
    movsd   40(%r10), %xmm2     # gamma (offset 5*8=40)

    maxsd   %xmm14, %xmm0       # max(rho, tiny)
    mulsd   %xmm1, %xmm2        # gamma * p
    divsd   %xmm0, %xmm2        # (gamma*p) / max(rho,tiny)
    sqrtsd  %xmm2, %xmm2        # sqrt -> c
    movsd   %xmm2, (%r11)       # store c

    addq    $56, %r10           # advance to next cell (7 doubles * 8)
    addq    $8, %r11            # advance c pointer
    decq    %rcx
    jne     .Lcompute_c

    # ---------------------------------------------------------
    # Second loop: compute shock[i] for i = 0 .. n-1
    # ---------------------------------------------------------
    movq    %r12, %rcx          # rcx = n (loop count)
    movq    %r13, %r10          # r10 = q_base_i (points to cell i-1)
    movq    %r15, %r11          # r11 = c_ptr_i (points to c[i-1])
    movq    %r8, %r9            # r9 = shock_ptr (output array)

.Lshock_loop:
    # Load pressures: p[i-1], p[i], p[i+1]
    movsd   32(%r10), %xmm0     # p[i-1]
    movsd   88(%r10), %xmm1     # p[i]   (56+32)
    movsd   144(%r10), %xmm2    # p[i+1] (112+32)

    # pmin = min(p[i-1], p[i], p[i+1])
    minsd   %xmm1, %xmm2
    minsd   %xmm0, %xmm2        # xmm2 = pmin

    # Load sound speeds: c[i-1], c[i], c[i+1]
    movsd   (%r11), %xmm3       # c[i-1]
    movsd   8(%r11), %xmm4      # c[i]
    movsd   16(%r11), %xmm5     # c[i+1]

    # cmin = min(c[i-1], c[i], c[i+1])
    minsd   %xmm4, %xmm5
    minsd   %xmm3, %xmm5        # xmm5 = cmin

    # div = 0.5 * (u[i+1] - u[i-1])
    movsd   8(%r10), %xmm0      # u[i-1] (offset 1*8=8)
    movsd   120(%r10), %xmm1    # u[i+1] (112+8)
    subsd   %xmm0, %xmm1        # u[i+1] - u[i-1]
    mulsd   LC_half(%rip), %xmm1# *0.5 -> div in xmm1

    # grad = |0.5 * (p[i+1] - p[i-1])|
    movsd   32(%r10), %xmm0     # p[i-1]
    movsd   144(%r10), %xmm3    # p[i+1]
    subsd   %xmm0, %xmm3        # p[i+1] - p[i-1]
    mulsd   LC_half(%rip), %xmm3# *0.5
    andpd   LC_abs_mask(%rip), %xmm3  # absolute value -> grad in xmm3

    # Condition 1: grad >= 0.5 * pmin
    mulsd   LC_half(%rip), %xmm2# 0.5 * pmin
    ucomisd %xmm2, %xmm3
    setae   %al                 # 1 if grad >= 0.5*pmin
    movzbl  %al, %eax

    # Condition 2: -(0.1 * cmin) >= div
    mulsd   LC_point1(%rip), %xmm5  # 0.1 * cmin
    xorpd   LC_sign_mask(%rip), %xmm5  # negate -> -0.1*cmin
    ucomisd %xmm1, %xmm5            # compare -0.1*cmin >= div
    setae   %bl
    movzbl  %bl, %ebx

    # shock[i] = (cond1 && cond2) ? 1 : 0
    andl    %ebx, %eax
    movq    %rax, (%r9)           # store long (0 or 1)

    # Advance pointers for next i
    addq    $56, %r10             # next cell group
    addq    $8, %r11              # next c triplet
    addq    $8, %r9               # next shock element
    decq    %rcx
    jne     .Lshock_loop

    # ---------------------------------------------------------
    # Epilogue: restore stack and registers
    # ---------------------------------------------------------
    addq    %r14, %rsp            # deallocate c array using saved size
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_shockdetect, .-spark_shockdetect
