    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # System V calling convention:
    #   rdi = n (long)
    #   rsi = x (const double*)
    # Returns xmm0 = sqrt(sum(x_i^2))

    vxorpd  %xmm0, %xmm0, %xmm0   # zero scalar accumulator
    vxorpd  %ymm1, %ymm1, %ymm1   # zero vector accumulator

    # Compute how many full 4-element vectors we can process
    mov     %rdi, %rax
    shr     $2, %rax              # rax = n / 4
    je      .Ltail                # if n < 4, go to tail

    # Main loop: process 4 doubles at a time
.Lloop:
    vmovupd (%rsi), %ymm2         # load 4 doubles
    vmulpd  %ymm2, %ymm2, %ymm2   # square each
    vaddpd  %ymm2, %ymm1, %ymm1   # accumulate
    add     $32, %rsi             # advance pointer by 32 bytes
    dec     %rax
    jne     .Lloop

    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm1, %xmm2 # get upper half
    vaddpd  %xmm2, %xmm1, %xmm1   # add halves
    vhaddpd %xmm1, %xmm1, %xmm1   # horizontal add
    vmovapd %xmm1, %xmm0          # copy scalar sum to xmm0 (low 64 bits)

    # Handle remaining elements (n % 4)
.Ltail:
    mov     %rdi, %rax
    and     $3, %rax              # remainder = n & 3
    je      .Lsqrt               # if none, skip

.Ltail_loop:
    movsd   (%rsi), %xmm1         # load one double
    mulsd   %xmm1, %xmm1          # square
    addsd   %xmm1, %xmm0          # accumulate
    add     $8, %rsi
    dec     %rax
    jne     .Ltail_loop

.Lsqrt:
    sqrtsd  %xmm0, %xmm0          # sqrt
    ret
    .size nrm2, .-nrm2
