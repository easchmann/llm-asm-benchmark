    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # System V AMD64: rdi = n (long), rsi = x (const double*)
    # We'll accumulate partial sums in ymm0 (4 doubles).

    vxorpd  %ymm0, %ymm0, %ymm0      # acc = 0.0 (4 doubles)
    
    # Handle n >= 4 with a loop. Use rcx as the loop counter (i).
    movq    %rdi, %rcx               # rcx = n
    shrq    $2, %rcx                 # rcx = n / 4 (number of 4-element groups)
    je      .Ltail                   # if n < 4, skip loop

    .align  16
.Lloop4:
    vmovupd (%rsi), %ymm2            # load 4 doubles from x[i..i+3]
    vmulpd  %ymm2, %ymm2, %ymm2      # square each element
    vaddpd  %ymm2, %ymm0, %ymm0      # acc += squares
    addq    $32, %rsi                # move pointer by 4 doubles
    decq    %rcx
    jnz     .Lloop4

.Ltail:
    # There are (n % 4) remaining elements (0,1,2,3).
    movq    %rdi, %rax
    andq    $3, %rax                 # remainder in rax
    jz      .Ldone                   # if remainder == 0, skip tail

    # Process remainder elements (1 to 3) using scalar code.
    movq    %rax, %rcx               # rcx = remainder
    xorl    %edx, %edx               # i = 0
    .align  16
.Ltail_loop:
    movsd   (%rsi,%rdx,8), %xmm2     # load single double
    mulsd   %xmm2, %xmm2             # square
    addsd   %xmm2, %xmm0             # add to low double of acc (ymm0's low lane)
    incq    %rdx
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    # Sum all 4 lanes of ymm0 and take sqrt.
    vhaddpd %ymm0, %ymm0, %ymm1      # ymm1 = [ (a0+a1), (a2+a3), (a0+a1), (a2+a3) ]
    vperm2f128 $0x01, %ymm1, %ymm1, %ymm2   # ymm2 = high 128 bits of ymm1
    vaddpd  %ymm1, %ymm2, %ymm0      # ymm0 = (a0+a1+a2+a3) duplicated in both lanes
    # Extract low double from ymm0 and compute sqrt
    vmovdqa %ymm0, %ymm1             # keep a copy
    vzeroupper                       # clear upper parts of ymm registers (optional)
    vsqrtsd %xmm1, %xmm1, %xmm0      # sqrt of low double

    ret
    .size   nrm2, .-nrm2
