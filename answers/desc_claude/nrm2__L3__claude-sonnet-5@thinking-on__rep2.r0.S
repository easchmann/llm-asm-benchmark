.text
.globl nrm2
.type nrm2,@function

nrm2:
    # rdi = n, rsi = x
    xorpd   %xmm0, %xmm0      # accumulator = 0.0
    xorq    %rcx, %rcx        # index = 0

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Lloop

.Ldone:
    sqrtsd  %xmm0, %xmm0
    ret

.size nrm2,.-nrm2
