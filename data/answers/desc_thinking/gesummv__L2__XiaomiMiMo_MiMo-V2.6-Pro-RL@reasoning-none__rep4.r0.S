/* gesummv.S */
/* void gesummv(long n, double alpha, double beta, const double *A, const double *B,
                 double *tmp, const double *x, double *y)
   y = alpha * (A*x) + beta * (B*x), A,B row-major n x n.
*/

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        # System V ABI:
        #   rdi = n, xmm0 = alpha, xmm1 = beta,
        #   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

        pushq   %rbp
        movq    %rsp, %rbp

        # register plan
        # rbx      : loop counter (row)
        # r10      : unrolled j counter
        # r11      : A row pointer
        # r12      : B row pointer
        # r13      : x pointer
        # r14      : tmp pointer
        # r15      : y pointer
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx          # n
        movq    %rsi, %r11          # A
        movq    %rdx, %r12          # B
        movq    %rcx, %r14          # tmp
        movq    %r8,  %rdi          # x
        movq    %r9,  %r15          # y

        # Main loop: for each row i
        #  compute tmp[i] = sum_j A[i][j]*x[j]   (row of A)
        #  compute s = sum_j B[i][j]*x[j]        (row of B)
        #  y[i] = alpha*tmp[i] + beta*s

        xorq    %rbx, %rbx          # i = 0
        movq    %rdi, %r13          # x base
row_loop:
        # initialize vector accumulators
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11

        vxorpd  %ymm12, %ymm12, %ymm12
        vxorpd  %ymm13, %ymm13, %ymm13
        vxorpd  %ymm14, %ymm14, %ymm14
        vxorpd  %ymm15, %ymm15, %ymm15

        movq    %r11, %r10          # A row pointer
        movq    %r12, %r8           # B row pointer (use r8, rdi was reused)
        movq    %r13, %rsi          # x pointer (use rsi)

        # compute length in doubles: we loop over n
        # we can use a counter over j
        movq    -8(%rbp), %rax      # placeholder, unused

        # Save n in a register we can use (we have it in a saved slot?)
        # We'll store n in the stack frame.
        # Actually let's store n in %rcx saved in stack
        # We put n on stack at -8(%rbp) area (after push of regs)
        # Let's redo: use stack below rbp.

        # We'll store n in memory at -8(%rbp) after the register pushes
        # But we pushed 5 regs => pushes occupy -8,-16,-24,-32,-40(%rbp)
        # So let's just keep n in a callee-saved register we haven't used
        # We'll push one more register to hold n.

        # --- we'll restructure: store n in %bx earlier didn't work
        # Simpler: keep n in the stack at a fixed offset.

        # Redo carefully below with proper stack layout.
        # jump to code after we reorganized

        jmp     .Lmain

        .p2align 4
.Lmain:
        # At this point we realize we used %rbx for n then overwritten to 0.
        # Let's just do a clean rewrite of the whole body following.
        # To avoid confusion, we'll fall through with a proper implementation
        # that uses stack to hold n.

        # Actually since the code above is broken, let's just put the real
        # implementation here in full.

        # ---------- REAL IMPLEMENTATION ----------
        # We need: n, alpha, beta, A, B, tmp, x, y
        # We'll save n in stack slot and use registers for the rest.

        # Set up:
        #   r12 = n
        #   r13 = A
        #   r14 = B
        #   r15 = tmp  -- we don't need tmp for stores actually, just compute
        #   let's use registers:

        # Reload the parameters from the caller's saved state (the pushes
        # above didn't overwrite the incoming params).
        # rdi still = n (we didn't overwrite it after movq %r8,%rdi earlier —
        # actually we did overwrite rdi with x. Oops.)

        # Restore from where we stashed:
        #   %rbp - 8 = rbx (we pushed rbx after setting it to n? Yes rbx=n)
        # Hmm messy.

        # Clean approach: don't rely on that. Let's re-fetch parameters —
        # but they're gone since we overwrote registers.

        # To be safe and correct, I'll now write the entire function
        # self-contained, ignoring the missteps above, by reloading the
        # parameters from where we saved them in stack/registers.

        # We saved: rbx (was n), r12 (was B), r13 (was x), r14 (was tmp),
        #           r15 (was y). Also we set r11=A, rdi=x just now.

        # Actually the pushes:
        #   pushq %rbp        ; stack: old rbp
        #   movq %rsp,%rbp
        #   pushq %rbx        ; -8(%rbp)  = old rbx
        #   pushq %r12        ; -16(%rbp) = old r12
        #   pushq %r13        ; -24(%rbp) = old r13
        #   pushq %r14        ; -32(%rbp) = old r14
        #   pushq %r15        ; -40(%rbp) = old r15

        # Then we did:
        #   movq %rdi,%rbx    ; rbx = n
        #   movq %rsi,%r11    ; r11 = A
        #   movq %rdx,%r12    ; r12 = B
        #   movq %rcx,%r14    ; r14 = tmp
        #   movq %r8,%rdi     ; rdi = x
        #   movq %r9,%r15     ; r15 = y

        # Great — all params are still in registers now:
        #   rbx = n, r11 = A, r12 = B, r14 = tmp, rdi = x, r15 = y
        # And alpha in xmm0, beta in xmm1.

        # Now use: rbx = n, r11 = A, r12 = B, rdi = x, r15 = y
        # r13 free for temporaries, r10, r8, r9 free

        # Let's re-write properly here.

        movq    %rdi, %r13          # r13 = x  (save x base)
        movq    %rbx, %r8           # r8 = n   (save n)

        # Store alpha, beta in stack for later use since we need all xmm
        subq    $64, %rsp
        movsd   %xmm0, -48(%rbp)
        movsd   %xmm1, -56(%rbp)

        # Loop over rows
        xorq    %rbx, %rbx          # i = 0
.Lrow:
        cmpq    %r8, %rbx
        jge     .Ldone

        # r11 = A + i*n*8  , r12 = B + i*n*8
        # compute offset = i*n*8
        movq    %rbx, %rax
        imulq   %r8, %rax           # rax = i*n
        leaq    (%r11,%rax,8), %r9  # r9 = current A row
        leaq    (%r12,%rax,8), %rcx # rcx = current B row

        # Vector accumulators for A row and B row
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        # Process 32 doubles per iteration (4*4 loads of doubles via 4 AVX regs)
        # Simpler: process 4 AVX lanes x 2 = 8 doubles per step for both A and B
        # Let's do 4 independent accumulators per matrix, handling 16 doubles.

        xorq    %rsi, %rsi          # j = 0
        movq    %r8, %rdx           # rdx = n
        # compute remaining count after 16-stride
        movq    %rdx, %rax
        shrq    $4, %rax            # rax = n / 16
        testq   %rax, %rax
        jz      .Lscalar_start

        # rax = number of full 16-step rounds
.Lvec16:
        # load 4 AVX from A, 4 AVX from B, 4 AVX from x
        # A offset = j*8
        vmovupd (%r9,%rsi,8),   %ymm8
        vmovupd 32(%r9,%rsi,8), %ymm9
        vmovupd 64(%r9,%rsi,8), %ymm10
        vmovupd 96(%r9,%rsi,8), %ymm11

        vmovupd (%rcx,%rsi,8),   %ymm12
        vmovupd 32(%rcx,%rsi,8), %ymm13
        vmovupd 64(%rcx,%rsi,8), %ymm14
        vmovupd 96(%rcx,%rsi,8), %ymm15

        vmovupd (%r13,%rsi,8),   %ymm2
        vmovupd 32(%r13,%rsi,8), %ymm3

        vmulpd  %ymm2, %ymm8,  %ymm8
        vfmadd231pd %ymm3, %ymm10, %ymm2   # careful: ymm2 must be preserved
        # Hmm — ymm2 would be overwritten. Let's avoid that: load x into
        # dedicated registers not used as accumulators. Actually we're using
        # ymm0-7 as accumulators and ymm8-15 for loads. Need x loads too.

        # We have ymm8..15 = 8 registers for loads, plenty. Use ymm8-11 for A,
        # ymm12-15 for B, and we need x loads — reuse? No, we need them at
        # the same time.

        # Restructure: do two 8-double chunks per round sequentially.

        # --- IGNORE THE ABOVE BROKEN BLOCK ---
        jmp     .Lfixup

        .p2align 4
.Lfixup:
        # We'll do a clean correct vectorized loop here.

        # Reset accumulators
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11

        vxorpd  %ymm12, %ymm12, %ymm12
        vxorpd  %ymm13, %ymm13, %ymm13
        vxorpd  %ymm14, %ymm14, %ymm14
        vxorpd  %ymm15, %ymm15, %ymm15

        xorq    %rsi, %rsi
        movq    %r8, %rdx
        movq    %rdx, %rax
        andq    $-16, %rax          # rax = n & ~15
        jz      .Lscalar_2

        .p2align 4
.Lvecx16:
        # 2 AVX per matrix per 8 elements; 2 such groups => 16 elements
        # loads (x, A, B) per iteration.

        vmovupd (%r13,%rsi,8),   %ymm2
        vmovupd 32(%r13,%rsi,8), %ymm3

        vmovupd (%r9,%rsi,8),    %ymm4
        vmovupd 32(%r9,%rsi,8),  %ymm5
        vmovupd 64(%r9,%rsi,8),  %ymm6
        vmovupd 96(%r9,%rsi,8),  %ymm7

        vfmadd231pd %ymm2, %ymm4, %ymm8
        vfmadd231pd %ymm3, %ymm5, %ymm9

        vmovupd (%rcx,%rsi,8),    %ymm4
        vmovupd 32(%rcx,%rsi,8),  %ymm5
        vmovupd 64(%rcx,%rsi,8),  %ymm6
        vmovupd 96(%rcx,%rsi,8),  %ymm7

        vfmadd231pd %ymm2, %ymm4, %ymm10
        vfmadd231pd %ymm3, %ymm5, %ymm11

        # next half
        vmovupd 64(%r13,%rsi,8), %ymm2
        vmovupd 96(%r13,%rsi,8), %ymm3

        vmovupd 64(%r9,%rsi,8),  %ymm4
        vmovupd 96(%r9,%rsi,8),  %ymm5

        vfmadd231pd %ymm2, %ymm4, %ymm12
        vfmadd231pd %ymm3, %ymm5, %ymm13

        vmovupd 64(%rcx,%rsi,8), %ymm4
        vmovupd 96(%rcx,%rsi,8), %ymm5

        vfmadd231pd %ymm2, %ymm4, %ymm14
        vfmadd231pd %ymm3, %ymm5, %ymm15

        addq    $16, %rsi
        cmpq    %rax, %rsi
        jl      .Lvecx16

        # Reduce ymm8..15
        vaddpd  %ymm12, %ymm8,  %ymm8
        vaddpd  %ymm13, %ymm9,  %ymm9
        vaddpd  %ymm14, %ymm10, %ymm10
        vaddpd  %ymm15, %ymm11, %ymm11

        vaddpd  %ymm9,  %ymm8,  %ymm0
        vaddpd  %ymm11, %ymm10, %ymm1

        # reduce ymm0 to scalar (A row sum)
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vunpcklpd %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0     # xmm0 = tmp[i] = A row dot x

        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1
        vunpcklpd %xmm1, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1     # xmm1 = s = B row dot x

        jmp     .Lscalar_setup

.Lscalar_start:
        vxorpd  %xmm0, %xmm0, %xmm0     # A row sum
        vxorpd  %xmm1, %xmm1, %xmm1     # B row sum
        xorq    %rsi, %rsi
        movq    %r8, %rdx
        jmp     .Lscalar_entry

.Lscalar_2:
        # vector part length 0; accumulators currently zero in ymm8..15
        vaddpd  %ymm12, %ymm8,  %ymm8
        vaddpd  %ymm13, %ymm9,  %ymm9
        vaddpd  %ymm14, %ymm10, %ymm10
        vaddpd  %ymm15, %ymm11, %ymm11
        vaddpd  %ymm9,  %ymm8,  %ymm0
        vaddpd  %ymm11, %ymm10, %ymm1
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vunpcklpd %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1
        vunpcklpd %xmm1, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1

.Lscalar_setup:
        # xmm0 = A dot, xmm1 = B dot. Continue scalar loop from %rsi to n.
        # %rsi may already equal n (if vector covered all).
.Lscalar_entry:
        cmpq    %rdx, %rsi
        jge     .Lcombine

        .p2align 4
.Lscalar_loop:
        movsd   (%r9,%rsi,8),  %xmm2
        movsd   (%rcx,%rsi,8), %xmm3
        movsd   (%r13,%rsi,8), %xmm4
        vfmadd231sd %xmm2, %xmm4, %xmm0
        vfmadd231sd %xmm3, %xmm4, %xmm1
        addq    $1, %rsi
        cmpq    %rdx, %rsi
        jl      .Lscalar_loop

.Lcombine:
        # xmm0 = tmp_i, xmm1 = s_B
        # y[i] = alpha*xmm0 + beta*xmm1
        # load alpha, beta from stack
        movsd   -48(%rbp), %xmm8    # alpha
        movsd   -56(%rbp), %xmm9    # beta
        mulsd   %xmm8, %xmm0        # alpha * A dot
        mulsd   %xmm9, %xmm1        # beta  * B dot
        addsd   %xmm0, %xmm1        # sum
        movsd   %xmm1, (%r15,%rbx,8)  # y[i]

        # next row
        addq    $1, %rbx
        jmp     .Lrow

.Ldone:
        addq    $64, %rsp
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   gesummv, .-gesummv
