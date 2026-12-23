.globl jacobi1d
.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Check n >= 3
    cmp $3, %rsi
    jl .Ldone

    # Load 1.0/3.0 into xmm0 (scalar for scalar part)
    movsd .Lone_third(%rip), %xmm0

    # Vector constant 1.0/3.0 in both lanes
    movdqa .Lvec_one_third(%rip), %xmm1

    # Outer loop over tsteps
.Louter:
    test %rdi, %rdi
    jz .Ldone

    # ========== Phase 1: B from A ==========
    mov $1, %r8          # i = 1
    lea -2(%rsi), %r10   # r10 = n-2
    mov %r10, %r11
    shr $1, %r10         # vec_count = (n-2)/2
    and $1, %r11         # rem = (n-2)%2

    test %r10, %r10
    jz .Lvec1_skip

.Lvec1_loop:
    mov %r8, %r9
    shl $3, %r9          # r9 = i*8
    movupd (%rdx,%r9,1), %xmm2   # A[i]
    movupd -8(%rdx,%r9,1), %xmm3 # A[i-1]
    movupd 8(%rdx,%r9,1), %xmm4  # A[i+1]

    addpd %xmm3, %xmm2
    addpd %xmm4, %xmm2
    mulpd %xmm1, %xmm2

    movupd %xmm2, (%rcx,%r9,1)   # B[i]

    addq $2, %r8
    dec %r10
    jnz .Lvec1_loop

.Lvec1_skip:
    test %r11, %r11
    jz .Lrem1_done

.Lrem1_loop:
    mov %r8, %r9
    shl $3, %r9
    movsd (%rdx,%r9,1), %xmm2       # A[i]
    addsd -8(%rdx,%r9,1), %xmm2     # +A[i-1]
    addsd 8(%rdx,%r9,1), %xmm2      # +A[i+1]
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rcx,%r9,1)       # B[i]

    inc %r8
    dec %r11
    jnz .Lrem1_loop

.Lrem1_done:

    # ========== Phase 2: A from B ==========
    mov $1, %r8
    lea -2(%rsi), %r10
    mov %r10, %r11
    shr $1, %r10
    and $1, %r11

    test %r10, %r10
    jz .Lvec2_skip

.Lvec2_loop:
    mov %r8, %r9
    shl $3, %r9
    movupd (%rcx,%r9,1), %xmm2   # B[i]
    movupd -8(%rcx,%r9,1), %xmm3 # B[i-1]
    movupd 8(%rcx,%r9,1), %xmm4  # B[i+1]

    addpd %xmm3, %xmm2
    addpd %xmm4, %xmm2
    mulpd %xmm1, %xmm2

    movupd %xmm2, (%rdx,%r9,1)   # A[i]

    addq $2, %r8
    dec %r10
    jnz .Lvec2_loop

.Lvec2_skip:
    test %r11, %r11
    jz .Lrem2_done

.Lrem2_loop:
    mov %r8, %r9
    shl $3, %r9
    movsd (%rcx,%r9,1), %xmm2       # B[i]
    addsd -8(%rcx,%r9,1), %xmm2     # +B[i-1]
    addsd 8(%rcx,%r9,1), %xmm2      # +B[i+1]
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdx,%r9,1)       # A[i]

    inc %r8
    dec %r11
    jnz .Lrem2_loop

.Lrem2_done:

    dec %rdi
    jmp .Louter

.Ldone:
    ret

.section .rodata
.align 16
.Lvec_one_third:
    .double 0.3333333333333333
    .double 0.3333333333333333
.Lone_third:
    .double 0.3333333333333333
