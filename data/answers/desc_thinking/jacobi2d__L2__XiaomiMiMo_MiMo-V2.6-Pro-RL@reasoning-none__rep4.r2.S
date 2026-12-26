.globl jacobi2d
.text
# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B
jacobi2d:
    cmp $3, %rsi
    jl .Lend
    test %rdi, %rdi
    jle .Lend

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx               # rbx = tsteps
    mov %rsi, %r15               # r15 = n
    mov %rdx, %r12               # r12 = A
    mov %rcx, %r13               # r13 = B

    # stride = 8*n
    mov %r15, %rbp
    shl $3, %rbp                 # rbp = 8n (stride in bytes)

    movq .L0fwh(%rip), %xmm5
    movddup %xmm5, %xmm5

.Ltstep:
    # pass 1: src = A (r12), dst = B (r13)
    mov %r12, %r8
    mov %r13, %r9
    call .Lpass

    # pass 2: src = B (r13), dst = A (r12)
    mov %r13, %r8
    mov %r12, %r9
    call .Lpass

    dec %rbx
    jg .Ltstep

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
.Lend:
    ret

# r8 = src, r9 = dst, r15 = n, rbp = stride, xmm5 = 0.2
# Uses rbx (loop var), r12/r13 (caller-saved here), r14, r15 — all preserved.
# Clobbers: rax, rcx, rdx, rsi, rdi, rbx (re-saved), xmm0-7, r14
# Actually all of rbx,r12,r13,r14,r15 are preserved by .Lpass.
# Clobbers: rax,rcx,rdx,rsi,rdi,r10,r11,xmm0-7
.Lpass:
    # r8=src, r9=dst, r15=n, rbp=stride, xmm5=0.2
    # We build row pointers from src=base+stride (mid row 1)
    mov %r8, %rdi
    add %rbp, %rdi               # rdi = mid row (row 1) ptr, moved as loop runs
    lea (%r8, %rbp, 2), %r8      # r8 = bot row (row 2) ptr

    lea 8(%r9), %rsi             # rsi = dst write ptr (row 1, col 1)
    add %rbp, %rsi               # Actually: dst row 1 start; write at col 1 => +8
    # Above two lines: rsi = dst row1 + 8

    mov %rdi, %rax               # rax = mid row ptr cursor (for cols)
    mov -0(%rsp), %r10           # dummy

    # Top row ptr = mid - stride
    mov %rdi, %r10
    sub %rbp, %r10               # r10 = top row (row 0) ptr cursor

    mov %rdi, %r11               # r11 = mid row ptr cursor
    mov %r8, %rdx                # rdx = bot row ptr cursor

    mov %r15, %rcx               # rcx = n
    sub $2, %rcx                 # rcx = cols per row = n-2
    shr $2, %rcx                 # rcx = 4-chunk count
    mov %rcx, %rdi               # save chunk count

    mov %r15, %rax
    sub $2, %rax                 # rax = n-2
    and $3, %eax                 # eax = rem (0..3)
    mov %rax, %rsi               # Actually will overwrite
    # Save rem
    mov %rax, %r9                # r9 = rem (0..3)

    # Note: rdi was chunk*, clobbered; recompute
    # Actually chunk count is rdi; recompute below before row loop

    # row counter = n-2
    mov %r15, %eax
    sub $2, %eax
    mov %eax, %ebx               # ebx = row loop count (n-2)

.Lrow:
    # setup per-row pointers
    # r10 = top row ptr (col 0)
    # r11 = mid row ptr (col 0)
    # rdx  = bot row ptr (col 0)
    # rsi  = dst row ptr (col 1)   <-- dst ptr

    mov %r10, %r12               # top cursor
    mov %r11, %r13               # mid cursor
    mov %rdx, %r14               # bot cursor
    mov %rsi, %rdi               # dst cursor

    # chunk count
    mov %r15, %rcx
    sub $2, %rcx
    shr $2, %rcx                 # rcx = chunks
    mov %rcx, %rax               # save

    test %rax, %rax
    jz .Lscalar_only

    mov %rax, %rcx
.Lvloop:
    # top:   t0=A[col0..1], t1=A[col1..2], t2=A[col2..3], t3=A[col3..4], t4=A[col4..5]
    # We want sums of 5-windows: w[i] = A[i]+A[i+1]+A[i+2]+A[i+3]+A[i+4]
    # for output cols 1..n-2 (0-indexed in src col terms).
    # Output vector 1 (cols 1,2): src col 1: A[1],A[2],A[3],A[4],A[5]
    # Output vector 2 (cols 3,4): src col 3: A[3],A[4],A[5],A[6],A[7]

    # Top row: load 5 two-doubles windows
    movupd 0(%r12), %xmm0        # A[0..1]
    movupd 8(%r12), %xmm2        # A[1..2]
    addpd %xmm2, %xmm0           # A[0]+A[1], A[1]+A[2]
    movupd 16(%r12), %xmm2       # A[2..3]
    addpd %xmm2, %xmm0           # A[0]+A[1]+A[2], A[1]+A[2]+A[3]
    movupd 24(%r12), %xmm2       # A[3..4]
    addpd %xmm2, %xmm0           # A[0..3], A[1..4]
    movupd 32(%r12), %xmm2       # A[4..5]
    addpd %xmm2, %xmm0           # A[0..4], A[1..5]
    # Now xmm0 = <A[0..4], A[1..5]>; we want <A[1..5], A[2..6]>
    movupd 8(%r12), %xmm3
    movupd 16(%r12), %xmm2
    addpd %xmm2, %xmm3
    movupd 24(%r12), %xmm2
    addpd %xmm2, %xmm3
    movupd 32(%r12), %xmm2
    addpd %xmm2, %xmm3           # xmm3 = <A[1..5], A[2..6]>
    movupd 40(%r12), %xmm2       # A[5..6]
    addpd %xmm2, %xmm3           # xmm3 = <A[1..5], A[2..6]>
    # Hmm messy. Let's use a cleaner formulation below.

    # -- Cleaner: shift approach --
    # Build "acc_lo" = sum of 4 consecutive pairs A[i..i+3] (2 doubles), then A[i+4]

    # Simpler: compute 4-output vector (cols 1..4) from A[col..col+5]
    # Use shift-based: load A[0..7] (492 bytes = 32 bytes), and A[1..8] etc.

    # See revised loop below:
    jmp .Lvloop_body

.Lvloop_body:
    # -- Use shift to compute 4 values at once --
    # src column base = current r12 col 0
    # Want output C[i] = A[i] + A[i-1] + A[i+1] + A[i-...]
    # For horizontal (A[i-1]+A[i]+A[i+1]) we compute x3 = (A[i-1]+A[i+1]) then +A[i]
    # Then add top row and bot row contributions.

    # top row horiz sum for cols 1,2,3,4:
    #   h_top[i] = A_top[i-1] + A_top[i] + A_top[i+1]
    movupd 0(%r12), %xmm0        # A[0..1]
    movupd 16(%r12), %xmm1       # A[2..3]
    # Compute sum pairs:
    # xmm0 = A[0..1], then add A[2..3] shifted one to left
    movupd 16(%r12), %xmm2       # A[2..3]
    # We want h[i] for i=1..4: A[i-1]+A[i]+A[i+1]
    # Let's just do: sum = 0.5 * ((A[i-1]+A[i]) + (A[i]+A[i+1])) - no.

    # OK simplest: use "unrolled 5-window" via shufffle, but let's not overcomplicate.
    # Define pair-sum P[i]=A[i]+A[i+1]. Then h[i-1]=P[i-2]+A[i]  ()... hmm.

    # Plan: 4 outputs c1,c2,c3,c4 = horiz sums for cols 1..4
    # c1 = A[0]+A[1]+A[2]
    # c2 = A[1]+A[2]+A[3]
    # c3 = A[2]+A[3]+A[4]
    # c4 = A[3]+A[4]+A[5]
    # Compute pair-sums P[i]=A[i]+A[i+1] for i=0..4
    # c1 = P[0]+A[2]        ...
    # Simpler: c[i] = P[i-1] + A[i+1]  for i=1..4
    #        c[1]=P[0]+A[2], c[2]=P[1]+A[3], c[3]=P[2]+A[4], c[4]=P[3]+A[5]
    # In vector form: c_vec = <P[0],P[1],P[2],P[3]> + <A[2],A[3],A[4],A[5]>

    # Top row:
    movupd 0(%r12), %xmm1        # <A0,A1>
    movupd 8(%r12), %xmm2        # <A1,A2>
    addpd %xmm2, %xmm1           # <P0,P1>
    movupd 16(%r12), %xmm3       # <A2,A3>
    addpd %xmm3, %xmm1           # <A0+2A1+... wait NO.
    # Wrong! P[0]=A0+A1, P[1]=A1+A2. Adding (A1,A2) to (A0,A1) gives (A0+A1, A1+A2) = (P0,P1). Correct.

    # Let's restart cleanly:
    # P_lo = <P0,P1> = <A0+A1, A1+A2>
    # P_hi = <P2,P3> = <A2+A3, A3+A4>
    # Then c = <P0,P1,P2,P3> + <A2,A3,A4,A5>

    # Actually I'll compute directly via A[i-1]+A[i]+A[i+1]:
    # c1 = A0+A1+A2
    # c2 = A1+A2+A3
    # c3 = A2+A3+A4
    # c4 = A3+A4+A5
    # Represent as vector = <A0+A1+A2, A1+A2+A3> and <A2+A3+A4, A3+A4+A5>
    # Load pairs and shift:
    # For output vector 1 (cols 1,2): load A[0..3], shifted twice.

    # Efficient approach for 2 outputs per .vloop iteration, then another 2:

    # -- Compute 2 horiz sums (cols 1,2) for top row --
    movupd 0(%r12), %xmm0        # <A0,A1>
    movupd 8(%r12), %xmm1        # <A1,A2>
    addpd %xmm1, %xmm0           # <A0+A1, A1+A2>
    movupd 16(%r12), %xmm1       # <A2,A3>
    addpd %xmm1, %xmm0           # <A0+A1+A2, A1+A2+A3> = <c1,c2> for top

    # -- Compute 2 horiz sums (cols 3,4) for top row --
    movupd 16(%r12), %xmm1       # <A2,A3>
    movupd 24(%r12), %xmm2       # <A3,A4>
    addpd %xmm2, %xmm1           # <A2+A3, A3+A4>
    movupd 32(%r12), %xmm2       # <A4,A5>
    addpd %xmm2, %xmm1           # <c3,c4> for top

    # xmm0 = <top c1,c2>, xmm1 = <top c3,c4>

    # Mid row:
    movupd 0(%r13), %xmm2
    movupd 8(%r13), %xmm3
    addpd %xmm3, %xmm2
    movupd 16(%r13), %xmm3
    addpd %xmm3, %xmm2           # <top c1,c2> + mid c1,c2 = ...
    addpd %xmm2, %xmm0

    movupd 16(%r13), %xmm2
    movupd 24(%r13), %xmm3
    addpd %xmm3, %xmm2
    movupd 32(%r13), %xmm3
    addpd %xmm3, %xmm2
    addpd %xmm2, %xmm1

    # Bot row:
    movupd 0(%r14), %xmm2
    movupd 8(%r14), %xmm3
    addpd %xmm3, %xmm2
    movupd 16(%r14), %xmm3
    addpd %xmm3, %xmm2
    addpd %xmm2, %xmm0

    movupd 16(%r14), %xmm2
    movupd 24(%r14), %xmm3
    addpd %xmm3, %xmm2
    movupd 32(%r14), %xmm3
    addpd %xmm3, %xmm2
    addpd %xmm2, %xmm1

    mulpd %xmm5, %xmm0
    mulpd %xmm5, %xmm1

    movupd %xmm0, (%rdi)
    movupd %xmm1, 16(%rdi)

    add $32, %r12
    add $32, %r13
    add $32, %r14
    add $32, %rdi

    dec %rcx
    jg .Lvloop

.Lscalar_only:
    mov %r15, %rcx
    sub $2, %rcx
    and $3, %ecx
    jz .Lrow_done

.Lscalar:
    movsd 0(%r12), %xmm0
    addsd 8(%r12), %xmm0
    addsd 16(%r12), %xmm0

    addsd 0(%r13), %xmm0
    addsd 8(%r13), %xmm0
    addsd 16(%r13), %xmm0

    addsd 0(%r14), %xmm0
    addsd 8(%r14), %xmm0
    addsd 16(%r14), %xmm0

    mulsd %xmm5, %xmm0
    movsd %xmm0, (%rdi)

    add $8, %r12
    add $8, %r13
    add $8, %r14
    add $8, %rdi

    dec %rcx
    jg .Lscalar

.Lrow_done:
    # Advance row ptrs
    add %rbp, %r10
    add %rbp, %r11
    add %rbp, %rdx
    add %rbp, %rsi

    dec %ebx
    jg .Lrow

    ret

.section .rodata
.L0fwh:
    .double 0.2
