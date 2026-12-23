# spark_shockdetect.S
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# AT&T syntax, System V calling convention

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    # Prologue - save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp           # space for locals
    
    # Save arguments
    movq    %rdi, %r15          # n
    movq    %rsi, %r12          # q base
    movq    %rcx, %r13          # shock base
    
    # Save tiny to stack immediately
    movsd   %xmm0, -8(%rbp)
    
    # Load constants
    movsd   .LC0(%rip), %xmm6   # 0.5
    movsd   .LC1(%rip), %xmm7   # 0.1
    
    # Loop over i = 0 .. n-1
    xorl    %ebx, %ebx          # i = 0
    cmpq    %r15, %rbx
    jge     .Lend

.Lloop:
    # Compute base offsets for cells i-1, i, i+1
    # q[7*(i+1)+v], so:
    #   cell i-1 => 7*i
    #   cell i   => 7*(i+1)
    #   cell i+1 => 7*(i+2)
    movq    %rbx, %rax
    imulq   $7, %rax, %rax      # 7*i for prev
    leaq    (%r12,%rax,8), %r9  # prev cell base
    leaq    56(%r9), %r10       # cur cell base (7 doubles * 8 bytes)
    leaq    112(%r9), %r11      # next cell base (14 doubles * 8 bytes)

    # Load pressures: index 4
    movsd   32(%r9),  %xmm0     # p_prev[4]
    movsd   32(%r10), %xmm1     # p_cur[4]
    movsd   32(%r11), %xmm2     # p_next[4]

    # Compute 0.5*|p_next - p_prev|
    subsd   %xmm0, %xmm2        # diff = p_next - p_prev
    movapd  %xmm2, %xmm3
    andpd   .LC3(%rip), %xmm3   # |diff|
    mulsd   %xmm6, %xmm3        # 0.5*|diff|

    # Find min pressure among prev, cur, next
    movapd  %xmm1, %xmm4        # min = p_cur
    minsd   %xmm0, %xmm4
    minsd   %xmm2, %xmm4
    mulsd   %xmm6, %xmm4        # 0.5*min_pressure

    # Condition 1: 0.5*|p_diff| >= 0.5*min_pressure
    comisd  %xmm4, %xmm3
    jb      .Lno_shock

    # Second condition: compute sound speeds
    movsd   -8(%rbp), %xmm10    # tiny

    # Prev cell sound speed
    movsd   0(%r9),  %xmm0      # density_prev
    movsd   40(%r9), %xmm1      # gamma_prev
    movsd   32(%r9), %xmm2      # pressure_prev
    mulsd   %xmm1, %xmm2        # gamma*pressure
    comisd  %xmm10, %xmm0
    jge     .Lden_ok_prev
    movapd  %xmm10, %xmm0       # density = tiny
.Lden_ok_prev:
    divsd   %xmm0, %xmm2        # gamma*p/density
    sqrtsd  %xmm2, %xmm4        # sound_speed_prev

    # Cur cell sound speed
    movsd   0(%r10), %xmm0      # density_cur
    movsd   40(%r10), %xmm1     # gamma_cur
    movsd   32(%r10), %xmm2     # pressure_cur
    mulsd   %xmm1, %xmm2
    comisd  %xmm10, %xmm0
    jge     .Lden_ok_cur
    movapd  %xmm10, %xmm0
.Lden_ok_cur:
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm5        # sound_speed_cur

    # Next cell sound speed
    movsd   0(%r11), %xmm0      # density_next
    movsd   40(%r11), %xmm1     # gamma_next
    movsd   32(%r11), %xmm2     # pressure_next
    mulsd   %xmm1, %xmm2
    comisd  %xmm10, %xmm0
    jge     .Lden_ok_next
    movapd  %xmm10, %xmm0
.Lden_ok_next:
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm2        # sound_speed_next

    # Find min sound speed
    movapd  %xmm5, %xmm1
    minsd   %xmm4, %xmm1
    minsd   %xmm2, %xmm1
    mulsd   %xmm7, %xmm1        # 0.1*min_sound

    # Compute 0.5*(u_next - u_prev)
    movsd   8(%r11), %xmm0      # u_next[1]
    movsd   8(%r9),  %xmm2      # u_prev[1]
    subsd   %xmm2, %xmm0        # u_next - u_prev
    mulsd   %xmm6, %xmm0        # 0.5*(u_next - u_prev)

    # Condition: 0.5*(u_next - u_prev) <= -0.1*min_sound
    movapd  %xmm1, %xmm3        # 0.1*min_sound
    xorpd   .LC4(%rip), %xmm3   # -0.1*min_sound
    comisd  %xmm3, %xmm0
    jg      .Lno_shock

    # Both conditions hold -> shock
    movq    $1, (%r13,%rbx,8)
    jmp     .Lnext_i

.Lno_shock:
    movq    $0, (%r13,%rbx,8)

.Lnext_i:
    incq    %rbx
    cmpq    %r15, %rbx
    jl      .Lloop

.Lend:
    # Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.LC0: .double 0.5
.LC1: .double 0.1
.LC3: .quad 0x7fffffffffffffff   # abs mask for double
.LC4: .quad 0x8000000000000000   # sign bit mask for negate
    .text
.size spark_shockdetect, .-spark_shockdetect
