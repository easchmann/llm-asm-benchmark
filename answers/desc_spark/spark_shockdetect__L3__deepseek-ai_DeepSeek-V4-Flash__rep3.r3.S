    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12          # n
    mov    %rsi, %r13          # q
    mov    %rcx, %r14          # shock

    # tiny is in xmm0
    movsd  %xmm0, %xmm4        # tiny

    # Load constants
    movsd  .Lhalf(%rip), %xmm5    # 0.5
    movsd  .Ltenth(%rip), %xmm6   # 0.1

    # Load 64-bit masks into XMM registers
    movq   .Labsmask(%rip), %rax
    movq   %rax, %xmm7
    movq   .Lsignbit(%rip), %rax
    movq   %rax, %xmm8

    xor    %ebp, %ebp          # i = 0

.Lloop:
    cmp    %r12, %rbp
    jae    .Ldone

    # Compute byte offsets:
    #   prev = 7*i doubles
    #   cur  = 7*(i+1) doubles
    #   next = 7*(i+2) doubles
    mov    %rbp, %rax
    imul   $7, %rax, %r8       # r8 = 7*i
    shl    $3, %r8             # convert to bytes
    lea    56(%r8), %r9        # r9 = (7*i+7)*8 bytes
    lea    112(%r8), %r10      # r10 = (7*i+14)*8 bytes

    # Load pressures (offset 4 doubles = 32 bytes from start)
    movsd  32(%r13,%r8), %xmm0    # p_prev
    movsd  32(%r13,%r9), %xmm1    # p_cur
    movsd  32(%r13,%r10), %xmm2   # p_next

    # Condition 1: |p_next - p_prev| >= 0.5 * min(p_prev,p_cur,p_next)
    subsd  %xmm0, %xmm2       # p_next - p_prev
    movapd %xmm2, %xmm3
    andpd  %xmm7, %xmm3       # |p_next - p_prev|

    # Compute min pressure
    movapd %xmm0, %xmm9
    minsd  %xmm1, %xmm9
    minsd  %xmm2, %xmm9       # min of all three

    mulsd  %xmm5, %xmm9       # 0.5 * min
    comisd %xmm9, %xmm3
    jb     .Lnotshock

    # Compute sound speeds for cells i-1, i, i+1
    # Cell i-1 (offset r8)
    movsd  (%r13,%r8), %xmm0      # rho_prev
    movsd  40(%r13,%r8), %xmm1    # gamma_prev (5*8=40)
    movsd  32(%r13,%r8), %xmm2    # p_prev

    comisd %xmm4, %xmm0
    jae    .Lskip_prev
    movsd  %xmm4, %xmm0
.Lskip_prev:
    mulsd  %xmm1, %xmm2
    divsd  %xmm0, %xmm2
    sqrtsd %xmm2, %xmm10       # c_prev

    # Cell i (offset r9)
    movsd  (%r13,%r9), %xmm0      # rho_cur
    movsd  40(%r13,%r9), %xmm1    # gamma_cur
    movsd  32(%r13,%r9), %xmm2    # p_cur

    comisd %xmm4, %xmm0
    jae    .Lskip_cur
    movsd  %xmm4, %xmm0
.Lskip_cur:
    mulsd  %xmm1, %xmm2
    divsd  %xmm0, %xmm2
    sqrtsd %xmm2, %xmm11       # c_cur

    # Cell i+1 (offset r10)
    movsd  (%r13,%r10), %xmm0     # rho_next
    movsd  40(%r13,%r10), %xmm1   # gamma_next
    movsd  32(%r13,%r10), %xmm2   # p_next

    comisd %xmm4, %xmm0
    jae    .Lskip_next
    movsd  %xmm4, %xmm0
.Lskip_next:
    mulsd  %xmm1, %xmm2
    divsd  %xmm0, %xmm2
    sqrtsd %xmm2, %xmm9        # c_next

    # min_c = min(c_prev, c_cur, c_next)
    movapd %xmm10, %xmm0
    minsd  %xmm11, %xmm0
    minsd  %xmm9, %xmm0

    # Compute 0.5*(u_next - u_prev)
    # x-velocity is at offset 1*8=8
    movsd  8(%r13,%r8), %xmm1    # u_prev
    movsd  8(%r13,%r10), %xmm2   # u_next
    subsd  %xmm1, %xmm2
    mulsd  %xmm5, %xmm2

    # Compute -0.1 * min_c
    mulsd  %xmm6, %xmm0
    xorpd  %xmm8, %xmm0         # negate

    # Condition 2: 0.5*(u_next-u_prev) <= -0.1 * min_c
    comisd %xmm0, %xmm2
    jg     .Lnotshock

    # Shock detected
    movq   $1, (%r14,%rbp,8)
    jmp    .Lnext

.Lnotshock:
    movq   $0, (%r14,%rbp,8)

.Lnext:
    inc    %rbp
    jmp    .Lloop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .section .rodata
.Lhalf:    .double 0.5
.Ltenth:   .double 0.1
.Labsmask: .quad 0x7fffffffffffffff
.Lsignbit: .quad 0x8000000000000000
    .size spark_shockdetect, .-spark_shockdetect
