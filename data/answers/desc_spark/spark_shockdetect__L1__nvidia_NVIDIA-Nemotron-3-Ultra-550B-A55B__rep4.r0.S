.section .rodata
.align 8
const_0_5:       .double 0.5
const_0_1:       .double 0.1
const_neg_0_1:   .double -0.1
abs_mask:        .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # Arguments:
    #   RDI = n (long)
    #   RSI = q (const double*)
    #   XMM0 = tiny (double)
    #   RDX = shock (long*)

    # Allocate stack space for c array (n+2 doubles)
    mov     %rdi, %rax
    add     $2, %rax                # n+2
    shl     $3, %rax                # *8 = byte size
    add     $31, %rax
    and     $-32, %rax              # align to 32 bytes
    mov     %rax, %r11              # save allocation size
    sub     %rax, %rsp
    mov     %rsp, %r10              # c_array pointer

    # Compute c[j] = sqrt(gamma * p / max(rho, tiny)) for j = -1 .. n
    # k = j+1 runs from 0 to n+1
    xor     %rcx, %rcx              # k = 0
    mov     %rdi, %r8
    add     $2, %r8                 # r8 = n+2 (loop limit)
.compute_c_loop:
    mov     %rcx, %rax
    imul    $56, %rax               # 56*k (7 doubles * 8 bytes)

    movsd   (%rsi,%rax), %xmm1      # rho  (offset 0)
    movsd   32(%rsi,%rax), %xmm2    # p    (offset 32)
    movsd   40(%rsi,%rax), %xmm3    # gamma (offset 40)

    maxsd   %xmm0, %xmm1            # max(rho, tiny)
    mulsd   %xmm2, %xmm3            # gamma * p
    divsd   %xmm1, %xmm3            # (gamma*p) / max(rho, tiny)
    sqrtsd  %xmm3, %xmm3            # sqrt -> c
    movsd   %xmm3, (%r10,%rcx,8)    # store c[k]

    inc     %rcx
    cmp     %r8, %rcx
    jl      .compute_c_loop

    # Load constants for shock detection loop
    movsd   const_0_5(%rip), %xmm4
    movsd   const_0_1(%rip), %xmm5
    movsd   const_neg_0_1(%rip), %xmm6
    movq    abs_mask(%rip), %xmm7

    # Shock detection loop for i = 0 .. n-1
    xor     %rcx, %rcx              # i = 0
.shock_loop:
    mov     %rcx, %rax
    imul    $56, %rax               # 56*i

    # Load pressures: p[i-1], p[i], p[i+1]
    movsd   32(%rsi,%rax), %xmm1    # p[i-1]
    movsd   88(%rsi,%rax), %xmm2    # p[i]
    movsd   144(%rsi,%rax), %xmm3   # p[i+1]

    # pmin = min(p[i-1], p[i], p[i+1])
    movsd   %xmm1, %xmm13
    minsd   %xmm2, %xmm13
    minsd   %xmm3, %xmm13           # xmm13 = pmin

    # Load sound speeds: c[i-1], c[i], c[i+1]
    movsd   (%r10,%rcx,8), %xmm8
    movsd   8(%r10,%rcx,8), %xmm9
    movsd   16(%r10,%rcx,8), %xmm10
    minsd   %xmm9, %xmm8
    minsd   %xmm10, %xmm8           # xmm8 = cmin

    # Load x-velocities: u[i-1], u[i+1]
    movsd   8(%rsi,%rax), %xmm11    # u[i-1]
    movsd   120(%rsi,%rax), %xmm12  # u[i+1]

    # div = 0.5 * (u[i+1] - u[i-1])
    subsd   %xmm11, %xmm12
    mulsd   %xmm4, %xmm12           # xmm12 = div

    # grad = |0.5 * (p[i+1] - p[i-1])|
    subsd   %xmm1, %xmm3
    mulsd   %xmm4, %xmm3
    andpd   %xmm7, %xmm3            # xmm3 = grad

    # Condition 1: grad >= 0.5 * pmin
    movsd   %xmm13, %xmm15
    mulsd   %xmm4, %xmm15           # xmm15 = 0.5 * pmin
    ucomisd %xmm15, %xmm3
    setae   %al
    movzbl  %al, %r8d               # r8 = condition1 (0 or 1)

    # Condition 2: -0.1 * cmin >= div
    movsd   %xmm8, %xmm14
    mulsd   %xmm6, %xmm14           # xmm14 = -0.1 * cmin
    ucomisd %xmm12, %xmm14
    setae   %al
    movzbl  %al, %r9d               # r9 = condition2 (0 or 1)

    # Combine conditions
    and     %r9, %r8                # r8 = 1 if both true else 0

    # Store result
    mov     %r8, (%rdx,%rcx,8)      # shock[i] = r8

    inc     %rcx
    cmp     %rdi, %rcx
    jl      .shock_loop

    # Deallocate stack
    add     %r11, %rsp
    ret

.size spark_shockdetect, .-spark_shockdetect
