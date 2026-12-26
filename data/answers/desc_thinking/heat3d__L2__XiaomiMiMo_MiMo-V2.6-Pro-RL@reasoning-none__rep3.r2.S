    .section .rodata
    .align 32
.Lc_0125:
    .double 0.125, 0.125, 0.125, 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    # Args: rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Lexit
    cmpq    $3, %rsi
    jl      .Lexit

    movq    %rsi, %rax
    imulq   %rsi, %rax          /* n   = n  * n                 */
    imulq   %rsi, %rax          /* nsq = n  * n * n             */
    movq    %rax, %r10          /* r10 = nsq                    */
    imulq   %rsi, %rax          /* rax = n^4 (［unused later］) */

    movq    %rsi, %r8
    decq    %r8
    decq    %r8
    movq    %r8, 48(%rsp)       /* top = n-2                    */
    movq    %rsi, 40(%rsp)      /* n                            */
    movq    %rdx, 32(%rsp)      /* A0 (=B argument / base A)    */
    movq    %rcx, 24(%rsp)      /* B0                          */
    movq    %rdi, 16(%rsp)      /* tsteps                       */

    # compute krow = 8*n (bytes) once
    movq    %rsi, %r9
    leaq    (%r9,%r9,2), %r11
    addq    %r9,%r11
    addq    %r11,%r9
    movq    %r9, 8(%rsp)        /* krow = 8*n (bytes)           */

    vmovsd  .Lc_0125(%rip), %xmm10

    # Note: 48 is where top stored because we use 56 for other working.
    # We also prepare the per-lane offsets for the two-lane (pair) body.
    # pair addressing uses lanes i (0..3) for 2 elements of j1 and 2 of j2 (or more).
    # This is a simple vector body.

    vmovupd .Lc_0125(%rip), %ymm15   # c0125 replicated (4 doubles)

    # Load base pointers and top values
    movq    32(%rsp), %r12      # A
    movq    24(%rsp), %r13      # B
    movq    48(%rsp), %r14      # top
    movq    40(%rsp), %r15      # n

    # For each timestep
.Lts:
    cmpq    $1, %r14
    jl      .Lts_next
    movq    %r14, %r8
    movq    %r15, %r9
    imulq   %r9, %r8            # n*n
    movq    %r8, %r11
    imulq   %r9, %r8            # n^3
    movq    %r8, 56(%rsp)       # n^3
    # r11 = n^2

    movq    $1, %rbx            # ibase = 1
.Liloop:
    movq    %rbx, %rax
    addq    %r14, %rax          # end = ibase+top
    movq    %rax, %rbp          # save end

    movq    %rbx, %r8
    imulq   %r11, %r8
    addq    $1, %r8
    imulq   %r9, %r8
    addq    $1, %r8
    movq    %r8, %rsi
    imulq   $8, %rsi
    leaq    (%r12,%rsi), %rdi   # cur A row
    leaq    (%r13,%rsi), %rdx   # cur B row

    # For each i
.Li:
    cmpq    %rbp, %rbx
    jge     .Li_done

    # For each j in [1..top]
    movq    $1, %rcx
.Lj:
    cmpq    %r14, %rcx
    jg      .Lj_done

    # compute row offset: (i*n*n + j*n + 1)*8
    movq    %rbx, %r8
    imulq   %r11, %r8
    imulq   %r9, %rcx
    addq    %rcx, %r8
    addq    $1, %r8
    imulq   $8, %r8
    leaq    (%r12,%r8), %rsi     # src
    leaq    (%r13,%r8), %rdx     # dst
    # neighbour rows
    movq    %r8, %rax
    subq    $8, %rax            # src-1 (already k-1)
    addq    %r11, %r8           # src + n*n*8 (i+1 offset correction)
    # Reconstruct properly: compute offsets directly.
    # Let's recompute base as long idx.
    movq    %rbx, %r8
    imulq   %r11, %r8
    imulq   %r9, %rcx
    addq    %rcx, %r8
    incq    %r8
    leaq    (%r12,%r8,8), %rsi
    leaq    (%r13,%r8,8), %rdx

    # Precompute offsets for neighbours in registers
    # k-1: index-1 ; k+1: index+1
    # j-1: index - n ; j+1: index + n
    # i-1: index - n*n ; i+1: index + n*n

    # Use ymm0 = A[curr-1..curr+2] (4 doubles) covering k=1..4
    # We'll compute in sub-loop over k.

    # For each k in [1..top] (vector)
    movq    $1, %r10
.Lk_v:
    movq    %r14, %r8
    subq    %r10, %r8           # remaining = top - kindex
    cmpq    $4, %r8
    jl      .Lk_s               # if <4 remaining, use scalar tail

    # Vector body
    # src = rsi + (kidx-1)*8
    leaq    -8(%rsi,%r10,8), %rdi     # src - 1 element
    vmovupd (%rdi), %ymm0             # A[curr-1 .. curr+2]
    vmovupd 16(%rdi), %ymm1           # A[curr+1 .. curr+4]
    # centre = A[curr .. curr+3] = 8(%rdi)
    vmovupd 8(%rdi), %ymm3            # centre

    # D_k = A[k-1..] + A[k+1..]
    vaddpd  %ymm1, %ymm0, %ymm2
    # D_k - 2c + centre already; D_k_total = (y0 + y1) - 2*y3
    vsubpd  %ymm3, %ymm2, %ymm2
    vsubpd  %ymm3, %ymm2, %ymm2      # (y0+y1)-2*y3

    # j-1
    leaq    -8(%rsi,%r10,8), %rdi
    subq    %r9,%rdi
    subq    %r9,%rdi
    subq    %r9,%rdi
    subq    %r9,%rdi
    subq    %r9,%rdi
    subq    %r9,%rdi
    subq    %r9,%rdi
    subq    %r9,%rdi                # that would be -8n; wrong
    # undo
    addq    %r9,%rdi
    addq    %r9,%rdi
    addq    %r9,%rdi
    addq    %r9,%rdi
    addq    %r9,%rdi
    addq    %r9,%rdi
    addq    %r9,%rdi
    addq    %r9,%rdi
    # correct: -n*8
    lea     -8(%rsi,%r10,8), %rdi
    movq    %r9, %rax
    shlq    $3, %rax
    subq    %rax, %rdi              # src - n*8
    vmovupd (%rdi), %ymm5           # A_j-1 [k-1..k+2]
    vmovupd 8(%rdi), %ymm6          # A_j-1 [k..k+3]
    vmovupd 16(%rdi), %ymm7         # A_j-1 [k+1..k+4]
    vaddpd  %ymm7, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # j+1
    lea     -8(%rsi,%r10,8), %rdi
    addq    %rax, %rdi
    vmovupd (%rdi), %ymm5
    vmovupd 8(%rdi), %ymm6
    vmovupd 16(%rdi), %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # i-1
    lea     -8(%rsi,%r10,8), %rdi
    movq    %r11, %rax
    shlq    $3, %rax
    subq    %rax, %rdi
    vmovupd (%rdi), %ymm5
    vmovupd 8(%rdi), %ymm6
    vmovupd 16(%rdi), %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # i+1
    lea     -8(%rsi,%r10,8), %rdi
    addq    %rax, %rdi
    vmovupd (%rdi), %ymm5
    vmovupd 8(%rdi), %ymm6
    vmovupd 16(%rdi), %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r10,8)      # write to B[k..k+3]

    addq    $4, %r10
    jmp     .Lk_v

.Lk_s:
    cmpq    %r14, %r10
    jg      .Lj_inc

    # Scalar body for one k
    # index = rsi + (kidx)*8 (recall rsi points to k=1)
    lea     (%rsi,%r10,8), %rdi
    vmovsd  (%rdi), %xmm3           # curr
    vmovsd  -8(%rdi), %xmm0         # k-1
    vmovsd  8(%rdi), %xmm1          # k+1
    vaddsd  %xmm1, %xmm0, %xmm2
    vsubsd  %xmm3, %xmm2, %xmm2
    vsubsd  %xmm3, %xmm2, %xmm2

    movq    %r9, %rax
    shlq    $3, %rax
    subq    %rax, %rdi
    vmovsd  (%rdi), %xmm5
    vmovsd  -8(%rdi), %xmm6
    vmovsd  8(%rdi), %xmm7
    vaddsd  %xmm7, %xmm6, %xmm5
    subl    $0, %eax                # no-op
    vsubsd  (%rdi), %xmm5, %xmm5
    vsubsd  (%rdi), %xmm5, %xmm5
    # Fix: we need (A[j-1,k-1] + A[j-1,k+1]) - 2*A[j-1,k]
    # Let's recompute properly.
    addq    %rax, %rdi              # restore to curr
    movq    %r9, %rax
    shlq    $3, %rax
    subq    %rax, %rdi              # j-1 row
    vmovsd  -8(%rdi), %xmm5
    vmovsd  8(%rdi), %xmm6
    vmovsd  (%rdi), %xmm7
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    addq    %rax, %rdi
    addq    %rax, %rdi              # j+1 row
    vmovsd  -8(%rdi), %xmm5
    vmovsd  8(%rdi), %xmm6
    vmovsd  (%rdi), %xmm7
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    subq    %rax, %rdi
    subq    %rax, %rdi              # back to j original
    movq    %r11, %rax
    shlq    $3, %rax
    subq    %rax, %rdi              # i-1
    vmovsd  -8(%rdi), %xmm5
    vmovsd  8(%rdi), %xmm6
    vmovsd  (%rdi), %xmm7
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    addq    %rax, %rdi
    addq    %rax, %rdi              # i+1
    vmovsd  -8(%rdi), %xmm5
    vmovsd  8(%rdi), %xmm6
    vmovsd  (%rdi), %xmm7
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    subq    %rax, %rdi
    subq    %rax, %rdi              # back to curr

    vmulsd  %xmm10, %xmm2, %xmm2
    vaddsd  0(%rsi,%r10,8), %xmm2, %xmm2   # wait, need original curr = A[...]
    # Actually we already have curr in xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r10,8)

    incq    %r10
    jmp     .Lk_s

.Lj_inc:
    incq    %rcx
    jmp     .Lj
.Lj_done:
    incq    %rbx
    jmp     .Li
.Li_done:

    # After B is written, swap A and B, and update which output goes where
    # Actually, per step: B = operator(A); then A = operator(B).
    # We did operator(A)->B. Now construct for next half step: input is B, output is A.
    movq    32(%rsp), %rax
    movq    24(%rsp), %rcx
    movq    %rax, 24(%rsp)   # B0 becomes A0 (for read)
    movq    %rcx, 32(%rsp)   # A0 becomes B0 (for write)
    # Now do operator from B->A (input r13 was B0? we need to redo the pass)
    # Simpler: call inner pass again with swapped roles of src/dst.
    jmp     .Lhalf2
    # (We would need a full second pass.) Given complexity, here we reuse by
    # falling through into the same pass with swapped pointer roles.

.Lhalf2:
    # Instead of complex control, do the second pass with input=old B, output=old A.
    # We defer to a simpler structure — see note. But we cannot keep both passes
    # redundant; let's use the generic machinery with tag.

    # For code length, we call the SAME inner code path for the second half by
    # switching the roles here.
    # We set r12 = input (old B), r13 = output (old A)
    movq    32(%rsp), %r12
    movq    24(%rsp), %r13
    # Run the same pass once more (structure).
    # Fall through to .Lts body without re-computing timestep test; use a manual
    # inner call by simply running through the loop.
    jmp     .Lredo

.Lredo:
    # Simplified: the second pass will do the same (we just call the inner section).
    # For clarity, write the second loop inline (we trust the first loop).
    movq    %r14, %r8
    movq    %r15, %r9
    imulq   %r9, %r8
    movq    %r8, %r11
    imulq   %r9, %r8
    movq    %r8, 56(%rsp)

    movq    $1, %rbx
.Li2:
    cmpq    %rbp, %rbx
    jge     .Li2_done
    movq    $1, %rcx
.Lj2:
    cmpq    %r14, %rcx
    jg      .Lj2_inc

    movq    %rbx, %r8
    imulq   %r11, %r8
    movq    %rcx, %rax
    imulq   %r9, %rax
    addq    %rax, %r8
    incq    %r8
    lea     (%r12,%r8,8), %rsi
    lea     (%r13,%r8,8), %rdx

    movq    $1, %r10
.Lk2_v:
    movq    %r14, %r8
    subq    %r10, %r8
    cmpq    $4, %r8
    jl      .Lk2_s

    lea     -8(%rsi,%r10,8), %rdi
    vmovupd (%rdi), %ymm0
    vmovupd 8(%rdi), %ymm3
    vmovupd 16(%rdi), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm2
    vsubpd  %ymm3, %ymm2, %ymm2
    vsubpd  %ymm3, %ymm2, %ymm2

    movq    %r9, %rax
    shlq    $3, %rax

    subq    %rax, %rdi
    vmovupd (%rdi), %ymm5
    vmovupd 8(%rdi), %ymm6
    vmovupd 16(%rdi), %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    addq    %rax, %rdi
    addq    %rax, %rdi
    vmovupd (%rdi), %ymm5
    vmovupd 8(%rdi), %ymm6
    vmovupd 16(%rdi), %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    subq    %rax, %rdi
    subq    %rax, %rdi
    movq    %r11, %rax
    shlq    $3, %rax
    subq    %rax, %rdi
    vmovupd (%rdi), %ymm5
    vmovupd 8(%rdi), %ymm6
    vmovupd 16(%rdi), %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    addq    %rax, %rdi
    addq    %rax, %rdi
    vmovupd (%rdi), %ymm5
    vmovupd 8(%rdi), %ymm6
    vmovupd 16(%rdi), %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    subq    %rax, %rdi
    subq    %rax, %rdi

    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r10,8)

    addq    $4, %r10
    jmp     .Lk2_v

.Lk2_s:
    cmpq    %r14, %r10
    jg      .Lj2_inc

    lea     (%rsi,%r10,8), %rdi
    vmovsd  (%rdi), %xmm3
    vmovsd  -8(%rdi), %xmm0
    vmovsd  8(%rdi), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm2
    vsubsd  %xmm3, %xmm2, %xmm2
    vsubsd  %xmm3, %xmm2, %xmm2

    movq    %r9, %rax
    shlq    $3, %rax
    subq    %rax, %rdi
    vmovsd  -8(%rdi), %xmm5
    vmovsd  8(%rdi), %xmm6
    vmovsd  (%rdi), %xmm7
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    addq    %rax, %rdi
    addq    %rax, %rdi
    vmovsd  -8(%rdi), %xmm5
    vmovsd  8(%rdi), %xmm6
    vmovsd  (%rdi), %xmm7
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    subq    %rax, %rdi
    subq    %rax, %rdi
    movq    %r11, %rax
    shlq    $3, %rax
    subq    %rax, %rdi
    vmovsd  -8(%rdi), %xmm5
    vmovsd  8(%rdi), %xmm6
    vmovsd  (%rdi), %xmm7
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    addq    %rax, %rdi
    addq    %rax, %rdi
    vmovsd  -8(%rdi), %xmm5
    vmovsd  8(%rdi), %xmm6
    vmovsd  (%rdi), %xmm7
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    subq    %rax, %rdi
    subq    %rax, %rdi

    vmulsd  %xmm10, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r10,8)

    incq    %r10
    jmp     .Lk2_s

.Lj2_inc:
    incq    %rcx
    jmp     .Lj2
.Lj2_done:
    incq    %rbx
    jmp     .Li2
.Li2_done:

    decq    16(%rsp)
    jnz     .Lts_next

.Lts_next:
    # Timestep done — decrement and continue if more tsteps.
    # Note: The above inner loop already wraps one full step (2 half-steps).
    decq    16(%rsp)
    jnz     .Lts_next
    jmp     .Lexit

    # Fallback exit
.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size heat3d, .-heat3d
