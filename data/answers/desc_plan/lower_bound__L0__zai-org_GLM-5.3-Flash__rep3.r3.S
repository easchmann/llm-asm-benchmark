/* lower_bound - four-lane lockstep binary search in AVX2/ymm, GNU as, AT&T.

   void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
   System V: n = rdi, sorted = rsi, q = rdx, keys = rcx, idx = r8.

   Each 64-bit lane runs exactly the scalar algorithm:
     lo = 0; hi = n;
     while (lo < hi) { mid = lo + (hi - lo)/2;
                       if (sorted[mid] < key) lo = mid + 1; else hi = mid; }
   Processed four queries per group in lockstep; every lane's result is
   bit-for-bit identical to the scalar reference.

   AT&T-syntax notes (rationale for construction):
   - vpcmpgtq a, b, c   -> c = (b > a) signed   (d = op2 > op1)
   - vpandn  a, b, c    -> c = ~b & a           (op2 is negated)
   - vpand / vpor are commutative.
   - vpaddq/vpsubq a, b, c  -> c = b +/- a
   Per-lane updates are done with and/andn/or arithmetic (rather than
   vpblendvb), sorted[mid] is fetched with four ordinary scalar loads
   (rather than a gather), and the tail group is handled by copying the
   remaining 1..3 keys through a stack scratch buffer (rather than
   masked vector load/store).  All indices used for the scalar loads are
   provably in range: mid = mid & active keeps real mids (< n) for active
   lanes and replaces frozen lanes' mids with 0 (n >= 1 so sorted[0] is
   always readable).  Frozen lanes keep their lo unchanged, which is the
   result that gets stored.  Invalid tail lanes search with key = 0 and
   are simply never stored. */

    .text
    .p2align 4
    .globl lower_bound
    .type  lower_bound, @function

/* Register map:
   rdi = n, then scratch (mid lane0 / lane2 load scratch)
   rsi = sorted base (kept, load base)
   rdx = full-group countdown (q >> 2)
   rcx = keys cursor (+32 per full group)
   r8  = idx cursor (+32 per full group)
   rbx = tail count q & 3 (callee-saved, pushed/popped)
   r9, r10, rax = scratch
   32(%rsp) = mode byte: 0 full group, 1 tail group
   (%rsp)..31(%rsp) = 32-byte scratch buffer
   ymm1 = lo4  ymm2 = hi4  ymm3 = key4  ymm4 = mid4  ymm5 = val4
   ymm6 = active mask  ymm7 = update mask  ymm8 = ones  ymm9 = zero
   ymm12 = broadcast n   ymm11/13/14 = temps */

lower_bound:
    push %rbx
    sub  $40, %rsp

    vmovq %rdi, %xmm0
    vpbroadcastq %xmm0, %ymm12      /* ymm12 = {n,n,n,n} */
    mov  $1, %rax
    vmovq %rax, %xmm0
    vpbroadcastq %xmm0, %ymm8       /* ymm8 = {1,1,1,1} (for mid+1) */
    vpxor %ymm9, %ymm9, %ymm9       /* ymm9 = {0,0,0,0} */

    mov  %rdx, %rbx                 /* rbx = q */
    mov  %rbx, %rax
    shr  $2, %rax
    mov  %rax, %rdx                 /* rdx = full groups = q >> 2 */
    and  $3, %rbx                   /* rbx = tail = q & 3 */

    test %rdx, %rdx
    jz   .Ltailstart

    .p2align 4
.Lfull:
    movb $0, 32(%rsp)
    vmovdqu (%rcx), %ymm3           /* key4 = keys[t..t+3] */
    vpxor  %ymm1, %ymm1, %ymm1      /* lo4 = 0 */
    vmovdqa %ymm12, %ymm2           /* hi4 = n */

/* Shared lockstep search (entered from full and tail groups). */
.Lsearch:
    vpsubq  %ymm1, %ymm2, %ymm0     /* diff4 = hi4 - lo4 (>= 0 invariant) */
    vpcmpgtq %ymm9, %ymm0, %ymm6    /* active4 = (diff4 > 0), i.e. lo < hi */
    vpmovmskb %ymm6, %eax
    test %eax, %eax
    jz   .Ldone                     /* every lane finished */
    vpsrlq $1, %ymm0, %ymm0         /* diff4 / 2 (diff4 >= 0) */
    vpaddq  %ymm1, %ymm0, %ymm4     /* mid4 = lo4 + (hi4 - lo4) / 2 */
    vpand   %ymm6, %ymm4, %ymm0     /* clamped mids: active lanes keep mid
                                       (always < n), frozen lanes get 0 */
    vpextrq $0, %xmm0, %rdi         /* mid lane0 */
    vpextrq $1, %xmm0, %rax         /* mid lane1 */
    vextracti128 $1, %ymm0, %xmm11
    vpextrq $0, %xmm11, %r9         /* mid lane2 */
    vpextrq $1, %xmm11, %r10        /* mid lane3 */
    mov  (%rsi,%rdi,8), %rdi        /* sorted[mid[0]] */
    mov  (%rsi,%rax,8), %rax        /* sorted[mid[1]] */
    mov  (%rsi,%r9,8), %r9          /* sorted[mid[2]] */
    mov  (%rsi,%r10,8), %r10        /* sorted[mid[3]] */
    mov  %rdi, (%rsp)
    mov  %rax, 8(%rsp)
    mov  %r9, 16(%rsp)
    mov  %r10, 24(%rsp)
    vmovdqu (%rsp), %xmm5           /* val4 low half */
    vinserti128 $1, 16(%rsp), %ymm5, %ymm5   /* val4 = sorted[mid] per lane */
    vpcmpgtq %ymm5, %ymm3, %ymm7    /* m = (key4 > val4) = sorted[mid] < key */
    vpand   %ymm6, %ymm7, %ymm7     /* gate: mk = active & m */
    vpaddq  %ymm8, %ymm4, %ymm13    /* mid + 1 */
    vpand   %ymm7, %ymm13, %ymm14   /* mk & (mid+1) */
    vpandn  %ymm1, %ymm7, %ymm0     /* ~mk & lo4 */
    vpor    %ymm0, %ymm14, %ymm1    /* lo4 = mk ? mid+1 : lo4 */
    vpandn  %ymm4, %ymm7, %ymm0     /* ~mk & mid */
    vpand   %ymm7, %ymm2, %ymm14    /* mk & hi4 */
    vpor    %ymm0, %ymm14, %ymm2    /* hi4 = mk ? hi4 : mid4 */
    jmp  .Lsearch

.Ldone:
    testb $1, 32(%rsp)
    jnz  .Ltailstore
    vmovdqu %ymm1, (%r8)            /* store all four results */
    add  $32, %rcx
    add  $32, %r8
    dec  %rdx
    jnz  .Lfull
    test %rbx, %rbx                 /* tail queries left? */
    jz   .Lout
    /* fall through into tail group */

.Ltailstart:
    movb $1, 32(%rsp)
    xor  %rdx, %rdx                 /* copy keys[q-tail .. q-1] to scratch */
.Lkc:
    mov  (%rcx,%rdx,8), %rax
    mov  %rax, (%rsp,%rdx,8)
    inc  %rdx
    cmp  %rbx, %rdx
    jl   .Lkc
.Lzc:                               /* pad remaining lanes with key 0 */
    movq $0, (%rsp,%rdx,8)
    inc  %rdx
    cmp  $4, %rdx
    jl   .Lzc
    vmovdqu (%rsp), %ymm3           /* key4 = valid keys, padding 0 */
    vpxor  %ymm1, %ymm1, %ymm1      /* lo4 = 0 */
    vmovdqa %ymm12, %ymm2           /* hi4 = n (padding lanes just search
                                       harmlessly; results not stored) */
    jmp  .Lsearch

.Ltailstore:
    vmovdqu %ymm1, (%rsp)
    xor  %rdx, %rdx
.Lts:
    mov  (%rsp,%rdx,8), %rax
    mov  %rax, (%r8,%rdx,8)
    inc  %rdx
    cmp  %rbx, %rdx
    jl   .Lts

.Lout:
    vzeroupper
    add  $40, %rsp
    pop  %rbx
    ret

    .size lower_bound, . - lower_bound

    .section .note.GNU-stack, "", @progbits
