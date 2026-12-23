/* spark_shockdetect.S */
.globl spark_shockdetect

.text

spark_shockdetect:
    # rdi = n
    # rsi = q
    # xmm0 = tiny
    # rdx = shock

    push %rbp
    movq %rsp, %rbp

    # Allocate stack space for c array: (n+2) doubles
    leaq 2(%rdi), %rax            # n+2
    shlq $3, %rax                 # *8 bytes
    subq %rax, %rsp
    andq $-32, %rsp               # align stack to 32 bytes

    # We'll store c array at rsp (aligned)
    movq %rsp, %r8                # r8 = c array base

    # We'll compute c[j] for j = -1 .. n (that's n+2 values)
    xorl %r9d, %r9d               # j index goes from 0 to n+1 (representing -1..n)
    movq %rdi, %r10               # n
    addq $2, %r10                 # n+2

.Lc_loop:
    # Compute address of cell j: q[7*(j+1) + offset] with offset per field
    # offset: density=0, u=1, v=2, w=3, p=4, gamma=5, e=6
    # We need rho, gamma, p for cell j
    leaq 1(%r9), %rcx             # j+1
    imulq $7, %rcx, %rcx
    leaq (%rsi,%rcx,8), %rcx      # base pointer for cell j

    # Load gamma, p, rho
    movsd 40(%rcx), %xmm1         # gamma[j] (offset 5*8)
    movsd 32(%rcx), %xmm2         # p[j]
    movsd 0(%rcx), %xmm3          # rho[j]

    # max(rho[j], tiny)
    maxsd %xmm0, %xmm3

    # gamma * p
    mulsd %xmm2, %xmm1

    # divide by rho
    divsd %xmm3, %xmm1

    # sqrt
    sqrtsd %xmm1, %xmm1

    # store to c[ j_index ]
    movsd %xmm1, (%r8,%r9,8)

    incq %r9
    cmpq %r10, %r9
    jne .Lc_loop

    # Main loop over i = 0..n-1
    xorl %r11d, %r11d             # i index
    movq %rdi, %r10               # n
    decq %r10                     # n-1 (loop count)

.Lshock_loop:
    # Compute cell i-1, i, i+1 indices relative to q primarily from i
    # We need p[i-1], p[i], p[i+1] and u[i-1], u[i+1]
    # Compute base addresses quickly.

    # p indices: (i-1)+1 = i => offset 4*8 in q[7*i + 4*8]
    # u for i-1: (i-1)+1 = i => offset 1*8 in q[7*i + 1*8]

    # Use temporaries:
    movq %r11, %rcx               # i
    movq %rcx, %rdx               # copy i
    imulq $7, %rcx, %rcx          # 7*i
    leaq (%rsi,%rcx,8), %rcx      # base for cell i (which is also i-1 with offset +1? careful)

    # Actually need i-1, i, i+1:
    # Cell index cell_k is at q[7*(k+1)]
    # So for k=i-1: base = q + 7*i*8
    # for k=i:   base = q + 7*(i+1)*8
    # for k=i+1: base = q + 7*(i+2)*8

    # We'll compute three pointers:
    movq %r11, %rax               # i
    movq %rax, %rbx
    imulq $7, %rax, %rax          # 7*i
    leaq (%rsi,%rax,8), %r12      # base for i-1

    leaq 56(%r12), %r13           # base for i   (7*8=56)
    leaq 56(%r13), %r14           # base for i+1

    # p values
    movsd 32(%r12), %xmm1         # p[i-1]
    movsd 32(%r13), %xmm2         # p[i]
    movsd 32(%r14), %xmm3         # p[i+1]

    # pmin
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1            # xmm1 = pmin

    # cmin from c array indices: c[i-1], c[i], c[i+1] correspond to c[ (i-1)+1 ] = c[i] ... wait c array is for j=-1..n so index mapping: c[j] is at c[j+1]
    # So for cells i-1,i,i+1: c indices are i, i+1, i+2 respectively (since j = cell index)
    # Our c base is r8, index = cell index+1

    movq %r11, %rax
    incq %rax                     # i+1 = index for cell i-1
    movsd (%r8,%rax,8), %xmm4     # c[i-1]
    movsd 8(%r8,%rax,8), %xmm5    # c[i]
    movsd 16(%r8,%rax,8), %xmm6   # c[i+1]
    minsd %xmm5, %xmm4
    minsd %xmm6, %xmm4            # xmm4 = cmin

    # div = 0.5 * (u[i+1] - u[i-1])
    movsd 8(%r14), %xmm5          # u[i+1]
    movsd 8(%r12), %xmm6          # u[i-1]
    subsd %xmm6, %xmm5
    mulsd .Lhalf(%rip), %xmm5     # xmm5 = div

    # grad = |0.5*(p[i+1] - p[i-1])|
    movsd 32(%r14), %xmm6
    movsd 32(%r12), %xmm7
    subsd %xmm7, %xmm6
    mulsd .Lhalf(%rip), %xmm6
    andpd .Labsmask(%rip), %xmm6  # absolute

    # Check grad >= 0.5 * pmin
    mulsd .Lhalf(%rip), %xmm1     # 0.5*pmin
    comisd %xmm6, %xmm1           # compare pmin_half vs grad
    ja .Lno_shock                # if pmin_half > grad -> no shock

    # Check -(0.1 * cmin) >= div
    mulsd .Lpoint1(%rip), %xmm4   # 0.1*cmin
    xorpd %xmm7, %xmm7
    subsd %xmm4, %xmm7            # -0.1*cmin
    comisd %xmm5, %xmm7           # compare -0.1*cmin vs div
    jb .Lno_shock                # if -0.1*cmin < div -> no shock

    # Shock = 1
    movq $1, (%rdx,%r11,8)
    jmp .Lnext

.Lno_shock:
    movq $0, (%rdx,%r11,8)

.Lnext:
    incq %r11
    cmpq %r10, %r11
    jle .Lshock_loop

    leave
    ret

.section .rodata
.align 8
.Lhalf:      .double 0.5
.Lpoint1:    .double 0.1
.Labsmask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff  # mask for abs on double
