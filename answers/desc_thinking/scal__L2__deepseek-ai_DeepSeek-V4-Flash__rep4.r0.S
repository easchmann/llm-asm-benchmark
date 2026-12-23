.globl scal
.text

# void scal(long n, double a, double *x)
# n in %rdi, a in %xmm0, x in %rsi
scal:
    # Use 4-way unrolled loop for AVX2 (process 4 doubles per iteration)
    # Check if n >= 4 to use vectorized path
    movq    %rdi, %rax          # copy n
    andq    $3, %rax            # n % 4
    jz      .Lvector_main       # if n % 4 == 0 go to vector loop

    # Scalar remainder handling (1-3 elements)
    # We could also handle this via vector, but this is simpler
    # We'll handle via 1-element loops to keep code small
    movq    %rdi, %rcx          # loop counter for remainder
    jmp     .Lscalar_entry

.Lvector_main:
    # Process 4 elements per iteration, n is multiple of 4
    movq    %rdi, %rcx
    shrq    $2, %rcx            # n/4 iterations
    vbroadcastsd %xmm0, %ymm1   # replicate a across 4 lanes

.Lvector_loop:
    testq   %rcx, %rcx
    jz      .Ldone              # if no iterations left

    vmovupd (%rsi), %ymm2       # load 4 doubles
    vmulpd  %ymm1, %ymm2, %ymm2 # multiply by a
    vmovupd %ymm2, (%rsi)       # store back

    addq    $32, %rsi           # advance x by 4 doubles (32 bytes)
    decq    %rcx
    jmp     .Lvector_loop

.Lscalar_entry:
    testq   %rcx, %rcx
    jz      .Ldone

    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)

    addq    $8, %rsi
    decq    %rcx
    jmp     .Lscalar_entry

.Ldone:
    vzeroupper                 # clear upper YMM state (optional)
    ret
