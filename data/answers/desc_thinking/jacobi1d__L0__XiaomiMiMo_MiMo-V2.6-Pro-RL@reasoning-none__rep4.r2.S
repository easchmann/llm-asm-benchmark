    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq %r12
    pushq %r13
    pushq %r14

    # Save n in r13, A in r10, B in r11
    movq %rsi, %r13   # n
    movq %rdx, %r10   # A
    movq %rcx, %r11   # B

    # Validate
    testq %rdi, %rdi
    jle .Ldone
    cmpq $3, %rsi
    jl .Ldone

    movq %rdi, %r12   # tsteps

    # Load 3.0
    movabsq $0x4008000000000000, %rax
    vmovq %rax, %xmm10
    vbroadcastsd %xmm10, %ymm10
    vbroadcastsd %xmm10, %xmm11

.Ltime_loop:
    movq %r12, %r14   # save tsteps countdown

    # ---------- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------
    call .Lcompute_phase

    # ---------- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------
    # We'll write a shared routine via swap of r10/r11 and call twice
    swapq %r10, %r11  # swap A and B pointers
    call .Lcompute_phase
    swapq %r10, %r11  # swap back

    movq %r14, %r12
    decq %r12
    jnz .Ltime_loop

.Ldone:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    ret

# Shared compute: read from [r10], write to [r11], count = r13-2
.Lcompute_phase:
    # build pointers
    movq %r13, %rcx
    subq $2, %rcx        # rcx = n-2
    movq %rcx, %r9
    leaq 8(%r10), %rdi   # &src[1]
    leaq 8(%r11), %rsi   # &dst[1]

    cmpq $4, %rcx
    jl .Ltail_phase

.Lvec_phase:
    vmovupd -8(%rdi), %ymm0    # src[i-1..i+2]  (4 elements)
    vmovupd 4(%rdi), %ymm1     # src[i+2..i+5]  ... wait, this is wrong
    # Actually we need sliding windows
    # Let me use a simpler vectorization
