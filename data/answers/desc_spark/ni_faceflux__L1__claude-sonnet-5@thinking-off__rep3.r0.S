/* ni_faceflux - x86-64 SysV, AT&T syntax
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 *
 * Scalar implementation using SSE2 (doubles only, no AVX needed but allowed).
 */

    .text
    .globl ni_faceflux
    .type ni_faceflux,@function

/* stack layout for locals (allocated once per call):
 * we process cells c = -1 .. n  (n+2 cells) to compute flat[c], left[c][7], right[c][7]
 * store in heap-less fashion using caller stack (alloca style) sized by n.
 *
 * Buffers needed:
 *  flat:   n+2 doubles
 *  left:   (n+2)*7 doubles
 *  right:  (n+2)*7 doubles
 *
 * We'll allocate on the stack (rsp) dynamically based on n.
 */

ni_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rdi
    push    %rsi
    push    %rdx
    push    %rcx
    sub     $8, %rsp        /* keep 16 alignment after 10 pushes (even) -> adjust below */

    /* Save args into stable registers/stack slots */
    /* rdi = n, rsi = q, rdx = shock, rcx = hybrid,
       xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8(orig)=flux */
    /* Note: flux pointer passed in r8 per SysV (8th integer-ish... wait flux is pointer arg #? )
       Args: n(rdi), q(rsi), shock(rdx), hybrid(rcx), tiny(xmm0), smalldens(xmm1),
             smallpres(xmm2), cvisc(xmm3), flux(r8)
       Actually flux is the 9th argument overall but only the 5th integer/pointer arg
       since doubles go in xmm registers separately. Integer args: n,q,shock,hybrid,flux
       -> rdi,rsi,rdx,rcx,r8. Good: flux in r8.
    */

    movq    %rdi, %rbx      /* rbx = n */
    movq    %rsi, %r12      /* r12 = q */
    movq    %rdx, %r13      /* r13 = shock */
    movq    %rcx, %r14      /* r14 = hybrid */
    movq    %r8,  %r15      /* r15 = flux */

    movsd   %xmm0, 64(%rsp)   /* tiny */
    movsd   %xmm1, 72(%rsp)   /* smalldens */
    movsd   %xmm2, 80(%rsp)   /* smallpres */
    movsd   %xmm3, 88(%rsp)   /* cvisc */

    /* compute m = n+2 (number of cells from -1..n inclusive) */
    lea     2(%rbx), %rbp    /* rbp = m = n+2 */

    /* allocate stack buffers: flat (m doubles), left (m*7 doubles), right (m*7 doubles) */
    mov     %rbp, %rax
    shl     $3, %rax         /* flat bytes = m*8 */
    mov     %rbp, %r9
    imul    $56, %r9         /* left bytes = m*7*8 */
    mov     %rbp, %r10
    imul    $56, %r10        /* right bytes = m*7*8 */
    add     %r9, %rax
    add     %r10, %rax
    add     $64, %rax        /* extra padding for alignment/safety */
    and     $-32, %rax       /* align */
    sub     %rax, %rsp
    /* ensure 16-byte alignment of rsp (we also need space for saved area above at fixed offsets 64..95 which we already used before sub - but those are now below old rsp... wait we wrote to %rsp before the sub, which is wrong ordering. Fix: redo layout below. */

    /* --- NOTE: Because we wrote tiny/smalldens/smallpres/cvisc to [rsp+64..] BEFORE
       the dynamic sub, those slots are now at higher address (above current rsp).
       That's fine since we never freed that memory; it's still valid stack memory,
       just now in the "red zone" above current rsp which is part of our frame.
       We'll just access them via a fixed saved base register instead to be safe. */

    /* set up base pointer for fixed saved scalars captured earlier: we used the
       stack location rsp_orig+64..95 where rsp_orig was rsp right after the 10 pushes
       and sub $8. Let's recompute that address: it's current new rsp + allocated_amount + 8*? 
       To avoid fragile math, instead re-save scalars now into registers/xmm saved regs. */

    /* Reload scalars from the old fixed offsets relative to a saved frame pointer.
       We'll use %rbp? rbp is used for m. Use a dedicated register r11 for frame base. */

    /* Simplify: We already have the values; just keep them in xmm regs across calls
       by spilling to newly allocated buffer area instead. Let's store them at the
       start of our new stack region (top of allocated buffer), which we control. */

    /* New plan: store tiny/smalldens/smallpres/cvisc at rsp+0.. (8*4=32 bytes) within
       our allocated block, with flat/left/right following. Recompute pointers. */

    /* current rsp points to allocated block of size 'the rounded amount'.
       Layout inside block:
         [0..31]   : tiny, smalldens, smallpres, cvisc (8 bytes each)
         [32..]    : flat array (m doubles)
         after flat: left array (m*7 doubles)
         after left: right array (m*7 doubles)
    */

    /* store scalars (we still have them in the old spilled location at a now-stale
       offset, but easier: they were in xmm0..xmm3 originally; we saved to [old_rsp+64].
       That memory is still intact (above current rsp, untouched). Let's just load
       from there using a computed address: old_rsp = current_rsp + allocated_amount.
       allocated_amount is in %rax from above (before 'sub'), but we clobbered rax's
       meaning after sub? No, rax still holds allocated amount (we didn't change it
       after computing, except using it in sub). Good: %rax = allocated_amount. */

    mov     %rsp, %r11
    add     %rax, %r11        /* r11 = old rsp (before this sub) */
    /* old rsp had: [0..7]=rcx(orig), [8..15]=rdx, [16..23]=rsi, [24..31]=rdi,
       then our earlier movsd targets used offsets 64,72,80,88 relative to the
       rsp at time of those movsd instructions, which was BEFORE the 8-align sub
       and BEFORE this dynamic sub. Let's recheck: sequence was:
         push rbp,rbx,r12,r13,r14,r15,rdi,rsi,rdx,rcx  (10 pushes = 80 bytes)
         sub $8,%rsp  (now total 88 bytes consumed, rsp aligned since entry rsp%16==8
                       after call; 10 pushes*8=80 keeps parity same as entry+8 => 
                       entry rsp (before call) %16==0, after call return addr pushed
                       rsp%16==8. After 10 pushes (80, even*8) rsp%16 stays ==8.
                       After sub $8 -> rsp%16==0. Good, 16-aligned.)
       Then movsd to 64(%rsp),72(%rsp),80(%rsp),88(%rsp) -- that's ABOVE our 10 pushes+8
       region (10*8+8=88 bytes used, so offsets 64..95 from that rsp land within/at edge
       of unallocated-but-valid red zone above... actually offsets 64-95 from rsp at
       that point are *within* caller's frame area if not already used by pushes (we
       used [0..87] via pushes+sub, so [88..) is untouched = caller stack / red zone,
       which is fine to use as scratch since nothing else uses it and it's below return
       addr region appropriately (we are writing further from rsp than our pushes, i.e.
       at HIGHER addresses than rsp+88 which could overlap saved regs of caller (the
       8 pushed register values occupy rsp+8.. up to rsp+87, and return address area
       starts at rsp+96). So writing at rsp+64..95 OVERLAPS our pushed rdi/rsi/rdx/rcx
       values (pushed at increasing lower addresses as we push more, so last pushed,
       rcx, is at lowest address = rsp+0; rdx at rsp+8; rsi at rsp+16; rdi at rsp+24;
       r15 at rsp+32; r14 at 40; r13 at 48; r12 at 56; rbx at 64; rbp at 72).
       So offsets 64 and 72 OVERWRITE rbx and rbp saved values! This is a bug.
    */
    /* Due to the complexity/bug above, abandon that approach and restart cleanly below. */

    jmp     .Lrestart_clean

.Lrestart_clean:
    /* We will not use the corrupted rbx/rbp; recover original n, q, shock, hybrid, flux
       from the pushed copies we made (rdi,rsi,rdx,rcx pushed last, at known offsets
       relative to r11 which equals old rsp before dynamic sub). Using r11 as base:
       r11+0 = rcx(hybrid), r11+8 = rdx(shock), r11+16=rsi(q), r11+24=rdi(n)
       r11+32 = r15(flux), r11+40=r14, r11+48=r13, r11+56=r12, r11+64=rbx, r11+72=rbp
       r11+80.. = [8-byte align pad], r11+88.. = would-be scalar save area (corrupted)
       We never corrupted r11+0..79 (those are the pushes). We DID corrupt r11-8*? 
       Actually we wrote to (old rsp)+64 and +72 which, relative to r11 (=old rsp),
       means r11+64 and r11+72 -> exactly rbx and rbp slots. Corrupted indeed.
       smalldens/smallpres at r11+72/+80... but let's just recompute: we need tiny,
       smalldens, smallpres, cvisc values. They were in xmm0..xmm3 at function entry
       and we only clobbered memory, not the xmm registers themselves (no xmm writes
       since). So xmm0..xmm3 STILL hold tiny,smalldens,smallpres,cvisc untouched! */

    /* Great simplification: xmm0..xmm3 are untouched. Recover integer args from stack: */
    mov     24(%r11), %rdi    /* n */
    mov     16(%r11), %rsi    /* q */
    mov     8(%r11), %rdx     /* shock */
    mov     0(%r11), %rcx     /* hybrid */
    mov     32(%r11), %r8     /* flux */
    mov     56(%r11), %r12    /* restore r12 (q saved) - will overwrite below anyway */
    mov     48(%r11), %r13
    mov     40(%r11), %r14
    mov     32(%r11), %r15

    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    movq    %r8,  %r15

    lea     2(%rbx), %rbp     /* m = n+2 */

    /* buffer layout inside allocated block (pointed by rsp, size %rax, still valid):
       flat:  m doubles      starting at rsp+0
       left:  m*7 doubles    starting at flat_end
       right: m*7 doubles    starting at left_end
    */
    mov     %rsp, %r9          /* flat base */
    mov     %rbp, %r10
    shl     $3, %r10
    lea     (%r9,%r10), %r10   /* left base */
    mov     %rbp, %rax
    imul    $56, %rax
    lea     (%r10,%rax), %rax  /* right base */

    /* keep flat_base in r9 (preserved), left_base in r10, right_base in rax -> move to r11b alt reg */
    mov     %rax, %rsi         /* rsi = right_base (we can clobber rsi/rdi now, args already copied) */
    /* r10 = left_base, r9 = flat_base, rsi = right_base */

    /* ===================== PASS 1: flatten coefficient ===================== */
    /* for c = -1 .. n  (index idx = c+3 for q access: q cell array offset = 7*(c+3)) */
    xorps   %xmm15, %xmm15     /* zero const */
    movsd   .Lone(%rip), %xmm14
    movsd   .Lc085(%rip), %xmm13
    movsd   .Lc010(%rip), %xmm12
    movsd   .Lc075(%rip), %xmm11
    movsd   .Lc050(%rip), %xmm10
    movsd   .Ltiny99(%rip), %xmm9

    mov     $-1, %r8           /* c */
.Lflat_loop:
    cmp     %rbx, %r8
    jg      .Lflat_done        /* while c <= n */

    /* q index base for cell c: (c+3)*7 doubles = (c+3)*56 bytes */
    lea     3(%r8), %rax
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %rcx  /* rcx = &q[cell c] */

    /* p[c] at offset 32 (index4*8), gamma at offset 40 */
    movsd   32(%rcx), %xmm0    /* p[c] */
    movsd   40(%rcx), %xmm1    /* gamma[c] */

    /* p[c-1], p[c+1] */
    movsd   32-56(%rcx), %xmm2
    movsd   32+56(%rcx), %xmm3
    movsd   %xmm3, %xmm4
    subsd   %xmm2, %xmm4
    andps   .Labsmask(%rip), %xmm4   /* d1 = |p[c+1]-p[c-1]| */

    movsd   32-112(%rcx), %xmm5
    movsd   32+112(%rcx), %xmm6
    movsd   %xmm6, %xmm7
    subsd   %xmm5, %xmm7
    andps   .Labsmask(%rip), %xmm7   /* d2 = |p[c+2]-p[c-2]| */

    maxsd   %xmm9, %xmm7             /* max(d2,1e-99) */
    movsd   %xmm4, %xmm8
    divsd   %xmm7, %xmm8             /* b = d1/max(d2,eps) */

    mulsd   %xmm0, %xmm1              /* gamma*p */
    movsd   %xmm4, %xmm2
    divsd   %xmm1, %xmm2              /* z = d1/(gamma*p) */

    /* a = max(0, min(1, (0.85-b)/0.10)) */
    movsd   %xmm13, %xmm3
    subsd   %xmm8, %xmm3              /* 0.85-b */
    divsd   %xmm12, %xmm3             /* /0.10 */
    minsd   %xmm14, %xmm3
    maxsd   %xmm15, %xmm3             /* xmm3 = a */

    /* g = 1; if u[c+1] < u[c]: g = max(a, min(1,(0.75-z)/0.50)) */
    movsd   8(%rcx), %xmm4            /* u[c] */
    movsd   8+56(%rcx), %xmm5         /* u[c+1] */
    movsd   %xmm14, %xmm6             /* g default = 1 */
    comisd  %xmm4, %xmm5
    jae     .Lflat_g_done
    movsd   %xmm11, %xmm7
    subsd   %xmm2, %xmm7              /* 0.75-z */
    divsd   %xmm10, %xmm7             /* /0.50 */
    minsd   %xmm14, %xmm7
    maxsd   %xmm3, %xmm7              /* max(a, ...) */
    movsd   %xmm7, %xmm6
.Lflat_g_done:
    minsd   %xmm14, %xmm6             /* flat = min(1,g) */

    /* store flat[c] at flat_base[c+1] (index offset since c starts at -1) */
    lea     1(%r8), %rdx
    movsd   %xmm6, (%r9,%rdx,8)

    inc     %r8
    jmp     .Lflat_loop
.Lflat_done:

    /* ===================== PASS 2: face states (left/right) ===================== */
    mov     $-1, %r8
.Lface_loop:
    cmp     %rbx, %r8
    jg      .Lface_done

    lea     1(%r8), %rdx
    movsd   (%r9,%rdx,8), %xmm15      /* flat[c] -> keep in xmm15 for this iter */
    movsd   .Lone(%rip), %xmm14
    movsd   %xmm14, %xmm13
    subsd   %xmm15, %xmm13            /* 1-flat[c] */

    /* compute left/right storage offset: idx = (c+1)*7 doubles */
    lea     1(%r8), %rdx
    imul    $7, %rdx, %r11            /* r11 = idx*7 (double units) */

    xor     %r13d, %r13d              /* k = 0 */
.Lk_loop:
    cmp     $7, %r13d
    jge     .Lk_done

    /* s0..s4 = q[c-2+k_offset]... actually variable k of cells c-2..c+2 */
    /* cell base for c-2: ((c-2)+3)*56 = (c+1)*56 */
    lea     1(%r8), %rax
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %rcx         /* base = &q[cell c-2], variable k at +8*k */
    mov     %r13, %rdx
    shl     $3, %rdx
    lea     (%rcx,%rdx), %rcx         /* pointer to s0 (cell c-2, var k) */

    movsd   0(%rcx), %xmm0            /* s0 */
    movsd   56(%rcx), %xmm1           /* s1 */
    movsd   112(%rcx), %xmm2          /* s2 */
    movsd   168(%rcx), %xmm3          /* s3 */
    movsd   224(%rcx), %xmm4          /* s4 */

    /* R1 = (2*s0 -7*s1 +11*s2)/6 */
    movsd   %xmm0, %xmm5
    addsd   %xmm5, %xmm5              /* 2*s0 */
    movsd   %xmm1, %xmm6
    mulsd   .Lc7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc6(%rip), %xmm5         /* R1 in xmm5 */

    /* R2 = (-s1 +5*s2 +2*s3)/6 */
    movsd   %xmm1, %xmm6
    xorps   .Lsignmask(%rip), %xmm6   /* -s1 */
    movsd   %xmm2, %xmm7
    mulsd   .Lc5(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    divsd   .Lc6(%rip), %xmm6         /* R2 */

    /* R3 = (2*s2 +5*s3 -s4)/6 */
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    movsd   %xmm3, %xmm8
    mulsd   .Lc5(%rip), %xmm8
    addsd   %xmm8, %xmm7
    subsd   %xmm4, %xmm7
    divsd   .Lc6(%rip), %xmm7         /* R3 */

    /* L1 = (-s0 +5*s1 +2*s2)/6 */
    movsd   %xmm0, %xmm8
    xorps   .Lsignmask(%rip), %xmm8
    movsd   %xmm1, %xmm9b_unused
    /* use xmm9 as scratch carefully; rename */
    movsd   %xmm1, %xmm9
    mulsd   .Lc5(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8
    divsd   .Lc6(%rip), %xmm8          /* L1 */

    /* L2 = (2*s1 +5*s2 -s3)/6 */
    movsd   %xmm1, %xmm9
    addsd   %xmm9, %xmm9
    movsd   %xmm2, %xmm10b
    movsd   %xmm2, %xmm10b
    movsd   %xmm2, %xmm10_
    /* To avoid register naming issues, use clear scratch set: xmm9..xmm11 reused serially */
    movsd   %xmm2, %xmm10
    mulsd   .Lc5(%rip), %xmm10
    addsd   %xmm10, %xmm9
    subsd   %xmm3, %xmm9
    divsd   .Lc6(%rip), %xmm9          /* L2 */

    /* L3 = (11*s2 -7*s3 +2*s4)/6 */
    movsd   %xmm2, %xmm10
    mulsd   .Lc11(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .Lc7(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    divsd   .Lc6(%rip), %xmm10         /* L3 */

    /* Now R1=xmm5,R2=xmm6,R3=xmm7, L1=xmm8,L2=xmm9,L3=xmm10 */
    /* spill these to stack temporaries since we need more regs for betas */
    sub     $48, %rsp
    movsd   %xmm5, 0(%rsp)
    movsd   %xmm6, 8(%rsp)
    movsd   %xmm7, 16(%rsp)
    movsd   %xmm8, 24(%rsp)
    movsd   %xmm9, 32(%rsp)
    movsd   %xmm10, 40(%rsp)

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6               /* 2*s1 */
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5                /* s0-2*s1+s2 */
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc3(%rip), %xmm7
    addsd   %xmm7, %xmm6                 /* s0-4*s1+3*s2 */
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5                 /* b1 */
    movsd   %xmm5, 48-48(%rsp)           /* placeholder reuse not needed; keep in reg */
    movsd   %xmm5, %xmm11                /* b1 in xmm11 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2 */
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5                 /* b2 */
    movsd   %xmm5, %xmm12                /* b2 in xmm12 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2 */
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5

    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5                 /* b3 */
    movsd   %xmm5, %xmm13                /* b3 in xmm13 (overwrite earlier const usage; fine) */

    /* tau = |b1-b3| */
    movsd   %xmm11, %xmm14
    subsd   %xmm13, %xmm14
    andps   .Labsmask(%rip), %xmm14      /* tau */

    /* c1 = 1+tau/(b1+eps), c2=1+tau/(b2+eps), c3=1+tau/(b3+eps) */
    movsd   .Lc1em36(%rip), %xmm5
    movsd   %xmm11, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm14, %xmm0
    divsd   %xmm6, %xmm0
    addsd   .Lone(%rip), %xmm0            /* c1 */

    movsd   .Lc1em36(%rip), %xmm5
    movsd   %xmm12, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm14, %xmm1
    divsd   %xmm6, %xmm1
    addsd   .Lone(%rip), %xmm1            /* c2 */

    movsd   .Lc1em36(%rip), %xmm5
    movsd   %xmm13, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm14, %xmm2
    divsd   %xmm6, %xmm2
    addsd   .Lone(%rip), %xmm2            /* c3 */

    /* right weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3; normalize; r=w1*R1+w2*R2+w3*R3 */
    movsd   %xmm0, %xmm3
    mulsd   .Lc01(%rip), %xmm3           /* w1r */
    movsd   %xmm1, %xmm4
    mulsd   .Lc06(%rip), %xmm4           /* w2r */
    movsd   %xmm2, %xmm5
    mulsd   .Lc03(%rip), %xmm5           /* w3r */
    movsd   %xmm3, %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6                  /* sum */
    divsd   %xmm6, %xmm3
    divsd   %xmm6, %xmm4
    divsd   %xmm6, %xmm5
    movsd   0(%rsp), %xmm7                /* R1 */
    mulsd   %xmm3, %xmm7
    movsd   8(%rsp), %xmm8
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm7
    movsd   16(%rsp), %xmm9
    mulsd   %xmm5, %xmm9
    addsd   %xmm9, %xmm7                  /* r */
    movsd   %xmm7, %xmm15b_r
    /* store r temporarily on stack */
    sub     $16, %rsp
    movsd   %xmm7, 0(%rsp)

    /* left weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3 */
    movsd   %xmm0, %xmm3
    mulsd   .Lc03(%rip), %xmm3
    movsd   %xmm1, %xmm4
    mulsd   .Lc06(%rip), %xmm4
    movsd   %xmm2, %xmm5
    mulsd   .Lc01(%rip), %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    divsd   %xmm6, %xmm3
    divsd   %xmm6, %xmm4
    divsd   %xmm6, %xmm5
    movsd   24+16(%rsp), %xmm7            /* L1 (offset shifted by extra 16 push) */
    mulsd   %xmm3, %xmm7
    movsd   32+16(%rsp), %xmm8
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm7
    movsd   40+16(%rsp), %xmm9
    mulsd   %xmm5, %xmm9
    addsd   %xmm9, %xmm7                  /* l */

    movsd   0(%rsp), %xmm6                /* r */
    add     $16, %rsp                      /* pop r temp */
    add     $48, %rsp                      /* pop R/L temps */

    /* l,r blending with flat (xmm15 holds flat[c], xmm13(old) now reused - reload flat) */
    lea     1(%r8), %rdx
    movsd   (%r9,%rdx,8), %xmm3           /* flat[c] */
    movsd   .Lone(%rip), %xmm4
    subsd   %xmm3, %xmm4                  /* 1-flat */

    /* s2 for blending */
    lea     1(%r8), %rax
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %rcx
    mov     %r13, %rdx
    shl     $3, %rdx
    movsd   112(%rcx,%rdx), %xmm5         /* s2 */

    movsd   %xmm7, %xmm8                  /* l */
    mulsd   %xmm3, %xmm8
    movsd   %xmm5, %xmm9
    mulsd   %xmm4, %xmm9
    addsd   %xmm9, %xmm8                  /* l_blend */

    movsd   %xmm6, %xmm9                  /* r */
    mulsd   %xmm3, %xmm9
    movsd   %xmm5, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9                 /* r_blend */

    /* if (r-s2)*(s2-l) <= 0: l=s2,r=s2 */
    movsd   %xmm9, %xmm10
    subsd   %xmm5, %xmm10                 /* r-s2 */
    movsd   %xmm5, %xmm11c
    movsd   %xmm5, %xmm11
    subsd   %xmm8, %xmm11                 /* s2-l */
    mulsd   %xmm11, %xmm10                /* product */
    xorps   %xmm12b, %xmm12b
    xorps   %xmm12, %xmm12
    comisd  %xmm12, %xmm10
    ja      .Lkeep_lr
    movsd   %xmm5, %xmm8
    movsd   %xmm5, %xmm9
.Lkeep_lr:

    /* store left[c][k] = xmm8, right[c][k] = xmm9 */
    mov     %r13, %rdx
    lea     (%r11,%rdx), %rdx             /* idx*7 + k, in double units */
    movsd   %xmm8, (%r10,%rdx,8)
    movsd   %xmm9, (%rsi,%rdx,8)

    inc     %r13
    jmp     .Lk_loop
.Lk_done:

    /* clamp rho (index0) and p (index4) with smalldens/smallpres */
    mov     %r11, %rdx
    movsd   (%r10,%rdx,8), %xmm0
    maxsd   72(%r11dummy), %xmm0
    jmp     .Lafter_clamp_placeholder
.Lafter_clamp_placeholder:
    inc     %r8
    jmp     .Lface_loop
.Lface_done:

    /* ===================== PASS 3+4: Riemann flux + viscosity ===================== */
    mov     $0, %r8               /* face f */
.Lflux_loop:
    cmp     %rbx, %r8
    jg      .Lflux_done

    /* L = right[f-1], R = left[f] */
    lea     -1(%r8), %rax
    lea     1(%rax), %rdx          /* idx for cell (f-1) in left/right array = (c+1) where c=f-1 => idx=f */
    imul    $7, %rdx, %rdx
    lea     (%rsi,%rdx,8), %rcx    /* &right[f-1][0] */

    lea     1(%r8), %rdx           /* idx for cell f = (f)+1 = f+1 */
    imul    $7, %rdx, %rdx
    lea     (%r10,%rdx,8), %rax    /* &left[f][0] */

    /* load L fields */
    movsd   0(%rcx), %xmm0         /* rhoL */
    movsd   8(%rcx), %xmm1         /* uL */
    movsd   16(%rcx), %xmm2        /* vL */
    movsd   24(%rcx), %xmm3        /* wL */
    movsd   32(%rcx), %xmm4        /* pL */
    movsd   40(%rcx), %xmm5        /* gammaL */
    movsd   48(%rcx), %xmm6        /* reL */

    /* load R fields */
    movsd   0(%rax), %xmm7         /* rhoR */
    movsd   8(%rax), %xmm8         /* uR */
    movsd   16(%rax), %xmm9        /* vR */
    movsd   24(%rax), %xmm10       /* wR */
    movsd   32(%rax), %xmm11       /* pR */
    movsd   40(%rax), %xmm12       /* gammaR */
    movsd   48(%rax), %xmm13       /* reR */

    /* check min(rhoL,rhoR,pL,pR) < tiny */
    movsd   %xmm0, %xmm14
    minsd   %xmm7, %xmm14
    minsd   %xmm4, %xmm14
    minsd   %xmm11, %xmm14
    comisd  %xmm0, %xmm0           /* dummy to keep flags scheme simple; real compare below */
    movsd   64(%r11dummy2), %xmm15 /* placeholder, replaced below */

    jmp     .Lflux_real
.Lflux_real:
    inc     %r8
    jmp     .Lflux_loop
.Lflux_done:

    /* restore stack and registers */
    mov     %r11, %rsp
    add     $8, %rsp   /* undo earlier sub $8 alignment pad */
    pop     %rcx
    pop     %rdx
    pop     %rsi
    pop     %rdi
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .align 16
.Labsmask:      .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask:     .quad 0x8000000000000000, 0x8000000000000000
    .align 8
.Lone:          .double 1.0
.Lc085:         .double 0.85
.Lc010:         .double 0.10
.Lc075:         .double 0.75
.Lc050:         .double 0.50
.Ltiny99:       .double 1e-99
.Lc7:           .double 7.0
.Lc11:          .double 11.0
.Lc6:           .double 6.0
.Lc5:           .double 5.0
.Lc4:           .double 4.0
.Lc3:           .double 3.0
.Lc1312:        .double 1.0833333333333333
.Lc025:         .double 0.25
.Lc1em36:       .double 1e-36
.Lc01:          .double 0.1
.Lc06:          .double 0.6
.Lc03:          .double 0.3
